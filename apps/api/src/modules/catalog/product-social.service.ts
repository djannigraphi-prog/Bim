import { Inject, Injectable } from '@nestjs/common';
import { and, asc, count, desc, eq, inArray, isNull, lt, or } from 'drizzle-orm';
import sharp from 'sharp';
import { Errors } from '../../common/errors';
import type { RequestMeta } from '../../common/request-meta';
import { uuidv7 } from '../../common/uuid';
import { DB, Database } from '../../database/database.module';
import { productComments, productMedia, productShares, products, shopMembers, shops, users } from '../../database/schema';
import type { AdminContext } from '../admin/admin.decorators';
import { AuditService } from '../audit/audit.service';
import { StorageService } from '../media/storage';
import { B_MARK_PATHS, B_MARK_VIEWBOX } from './b-mark';
import { BimShopService } from './bimshop.service';

const PAGE = 20;
/** Statuts visibles du public : publié, ou maintenu après vérification de l'équipe. */
const VISIBLE = ['published', 'kept'] as const;

/**
 * V1-1011-S (10/11/2026, décisions du fondateur) — Commentaires, partages et téléchargement des photos du BimShop.
 * - Commentaires : aucun auteur ne supprime le sien (pas de route). Le marchand qui signale un commentaire le fait
 *   masquer aussitôt (provisoire) ; l'équipe BIM vérifie puis supprime définitivement, ou le maintient et ouvre une
 *   enquête sur la boutique (le commentaire peut prévenir d'une arnaque ou d'un produit dangereux).
 * - Partages : comptés une fois par personne connectée.
 * - Téléchargement : photos seulement, avec un filigrane discret (symbole B et nom de la boutique) ; jamais l'original
 *   sans filigrane, jamais les vidéos ; le marchand peut fermer le téléchargement de ses photos.
 */
@Injectable()
export class ProductSocialService {
  constructor(
    @Inject(DB) private readonly db: Database,
    private readonly shop: BimShopService,
    private readonly storage: StorageService,
    private readonly audit: AuditService,
  ) {}

  // --------------------------------------------------------------------------------------------- Commentaires

  async comments(productId: string, cursor?: string) {
    await this.shop.visibleProduct(productId);
    const c = cursor ? decode(cursor) : null;
    const rows = await this.db
      .select({ c: productComments, u: { id: users.id, username: users.username, fullName: users.fullName } })
      .from(productComments)
      .innerJoin(users, eq(users.id, productComments.authorId))
      .where(
        and(
          eq(productComments.productId, productId),
          inArray(productComments.status, [...VISIBLE]),
          eq(users.status, 'active'),
          c ? or(lt(productComments.createdAt, c.at), and(eq(productComments.createdAt, c.at), lt(productComments.id, c.id))) : undefined,
        ),
      )
      .orderBy(desc(productComments.createdAt), desc(productComments.id))
      .limit(PAGE + 1);
    const page = rows.slice(0, PAGE);
    const last = page[page.length - 1];
    return {
      items: page.map(({ c: x, u }) => ({ id: x.id, text: x.body, createdAt: x.createdAt, author: u, reviewed: x.status === 'kept' })),
      nextCursor: rows.length > PAGE && last ? encode(last.c.createdAt, last.c.id) : null,
    };
  }

  async addComment(userId: string, productId: string, text: string, meta: RequestMeta) {
    await this.shop.visibleProduct(productId);
    const body = text.trim();
    if (!body) throw Errors.validation({ fields: { text: ['Écris ton commentaire.'] } });
    if (body.length > 500) throw Errors.validation({ fields: { text: ['500 caractères au plus.'] } });
    const id = uuidv7();
    const [row] = await this.db.insert(productComments).values({ id, productId, authorId: userId, body }).returning();
    await this.audit.log({ actorType: 'user', actorId: userId, action: 'bimshop.comment_added', targetType: 'product', targetId: productId, ip: meta.ip, userAgent: meta.userAgent, metadata: { commentId: id } });
    return { id, text: row.body, createdAt: row.createdAt, reviewed: false };
  }

  /** Le marchand (propriétaire ou membre de l'équipe) signale un commentaire sous un de ses articles : masqué aussitôt. */
  async reportComment(userId: string, commentId: string, reason: string | undefined, meta: RequestMeta) {
    const [row] = await this.db
      .select({ c: productComments, shopId: products.shopId, ownerId: shops.ownerUserId })
      .from(productComments)
      .innerJoin(products, eq(products.id, productComments.productId))
      .innerJoin(shops, eq(shops.id, products.shopId))
      .where(eq(productComments.id, commentId));
    if (!row || !(VISIBLE as readonly string[]).includes(row.c.status)) throw Errors.notFound('Commentaire');
    if (row.ownerId !== userId) {
      const [member] = await this.db
        .select({ userId: shopMembers.userId })
        .from(shopMembers)
        .where(and(eq(shopMembers.shopId, row.shopId), eq(shopMembers.userId, userId), isNull(shopMembers.revokedAt)));
      if (!member) throw Errors.forbidden('Seule la boutique de cet article peut signaler un commentaire ici. Pour un autre problème, signale la publication.');
    }
    // Un commentaire maintenu après vérification ne se masque plus en le signalant à nouveau.
    if (row.c.status === 'kept') throw Errors.conflict('COMMENT_ALREADY_REVIEWED', 'L’équipe BIM a déjà vérifié ce commentaire et l’a maintenu.');
    const done = await this.db
      .update(productComments)
      .set({ status: 'pending', reportedBy: userId, reportReason: reason?.trim().slice(0, 300) || null, reportedAt: new Date() })
      .where(and(eq(productComments.id, commentId), eq(productComments.status, 'published')))
      .returning({ id: productComments.id });
    if (done.length) {
      await this.audit.log({ actorType: 'user', actorId: userId, action: 'bimshop.comment_reported', targetType: 'product_comment', targetId: commentId, ip: meta.ip, userAgent: meta.userAgent, metadata: { shopId: row.shopId } });
    }
    return { id: commentId, status: 'pending' as const };
  }

  /** Équipe BIM : commentaires signalés par les marchands, en attente de décision. */
  async pendingComments() {
    const rows = await this.db
      .select({ c: productComments, product: { id: products.id, title: products.title, reference: products.reference }, shop: { id: shops.id, name: shops.name, slug: shops.slug }, author: { id: users.id, username: users.username } })
      .from(productComments)
      .innerJoin(products, eq(products.id, productComments.productId))
      .innerJoin(shops, eq(shops.id, products.shopId))
      .innerJoin(users, eq(users.id, productComments.authorId))
      .where(eq(productComments.status, 'pending'))
      .orderBy(asc(productComments.reportedAt))
      .limit(100);
    return { items: rows.map((r) => ({ id: r.c.id, text: r.c.body, createdAt: r.c.createdAt, reportedAt: r.c.reportedAt, reportReason: r.c.reportReason, product: r.product, shop: r.shop, author: r.author })) };
  }

  /**
   * Verdict de l'équipe : `remove` (suppression définitive) ou `keep` (commentaire rétabli, enquête ouverte sur la
   * boutique, consignée au journal d'audit).
   */
  async resolveComment(a: AdminContext, commentId: string, decision: 'remove' | 'keep', resolution: string, meta: RequestMeta) {
    const [row] = await this.db
      .update(productComments)
      .set({ status: decision === 'remove' ? 'removed' : 'kept', resolvedBy: a.adminId, resolvedAt: new Date(), resolution: resolution.trim().slice(0, 500) })
      .where(and(eq(productComments.id, commentId), eq(productComments.status, 'pending')))
      .returning({ id: productComments.id, productId: productComments.productId });
    if (!row) throw Errors.conflict('COMMENT_NOT_PENDING', 'Ce commentaire est introuvable ou déjà traité.');
    await this.audit.log({ actorType: 'admin', actorId: a.adminId, action: decision === 'remove' ? 'admin.product_comment_removed' : 'admin.product_comment_kept', targetType: 'product_comment', targetId: commentId, ip: meta.ip, userAgent: meta.userAgent });
    if (decision === 'keep') {
      const [p] = await this.db.select({ shopId: products.shopId }).from(products).where(eq(products.id, row.productId));
      await this.audit.log({ actorType: 'admin', actorId: a.adminId, action: 'admin.shop_investigation_opened', targetType: 'shop', targetId: p?.shopId ?? null, ip: meta.ip, userAgent: meta.userAgent, metadata: { commentId, reason: resolution.trim().slice(0, 500) } });
    }
    return { id: commentId, status: decision === 'remove' ? ('removed' as const) : ('kept' as const) };
  }

  // ------------------------------------------------------------------------------------------------ Partages

  async share(userId: string, productId: string) {
    await this.shop.visibleProduct(productId);
    await this.db.insert(productShares).values({ productId, userId }).onConflictDoNothing();
    const [{ n }] = await this.db.select({ n: count() }).from(productShares).where(eq(productShares.productId, productId));
    return { shares: n };
  }

  // ----------------------------------------------------------------------------------------- Téléchargement

  /** Photo n° `position` (0 = la première) avec le filigrane BIM, en JPEG. */
  async download(productId: string, position: number) {
    const { p, s } = await this.shop.visibleProduct(productId);
    if (!s.allowPhotoDownload) throw Errors.forbidden('Cette boutique ne permet pas de télécharger ses photos.');
    if (!this.storage.available) throw Errors.notConfigured('Le téléchargement des photos');
    const media = await this.db.select().from(productMedia).where(eq(productMedia.productId, p.id)).orderBy(asc(productMedia.position));
    const m = media[position];
    if (!m) throw Errors.notFound('Photo');
    const body = await watermark(await this.storage.read(m.storageKey), s.name);
    return { body, filename: `${p.reference}-${position + 1}.jpg` };
  }
}

/** Filigrane discret : symbole B et nom de la boutique, gris clair, faible opacité, en bas à droite. */
export async function watermark(image: Buffer, shopName: string): Promise<Buffer> {
  const img = sharp(image, { failOn: 'error' }).rotate();
  const meta = await img.metadata();
  const w = meta.width ?? 1080;
  const h = meta.height ?? 1080;
  const unit = Math.max(12, Math.round(Math.min(w, h) * 0.028));
  const name = escapeXml(shopName.slice(0, 60));
  const textW = Math.round(unit * 0.62 * name.length);
  const markW = Math.round(unit * 0.8);
  const boxW = markW + Math.round(unit * 0.4) + textW;
  const boxH = Math.round(unit * 1.1);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${boxW}" height="${boxH}">
  <g opacity="0.55">
    <svg x="0" y="0" width="${markW}" height="${boxH}" viewBox="${B_MARK_VIEWBOX}" preserveAspectRatio="xMidYMid meet">
      ${B_MARK_PATHS.map((d) => `<path fill="#EDEDF0" d="${d}"/>`).join('')}
    </svg>
    <text x="${markW + Math.round(unit * 0.4)}" y="${Math.round(boxH * 0.76)}" font-family="Inter, DejaVu Sans, Arial, sans-serif" font-size="${unit}" font-weight="400" fill="#EDEDF0">${name}</text>
  </g>
</svg>`;
  const margin = Math.round(unit * 1.2);
  return img
    .composite([{ input: Buffer.from(svg), left: Math.max(0, w - boxW - margin), top: Math.max(0, h - boxH - margin) }])
    .jpeg({ quality: 90, mozjpeg: true })
    .toBuffer();
}

function escapeXml(s: string) {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

function encode(at: Date, id: string) {
  return Buffer.from(JSON.stringify({ at: at.toISOString(), id })).toString('base64url');
}

function decode(cursor: string): { at: Date; id: string } {
  try {
    const v = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8')) as { at: string; id: string };
    const at = new Date(v.at);
    if (Number.isNaN(at.getTime()) || typeof v.id !== 'string' || !/^[0-9a-f-]{36}$/i.test(v.id)) throw new Error('bad');
    return { at, id: v.id };
  } catch {
    throw Errors.validation({ fields: { cursor: ['Curseur invalide.'] } });
  }
}
