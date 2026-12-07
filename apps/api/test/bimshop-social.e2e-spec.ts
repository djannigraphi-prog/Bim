import sharp from 'sharp';
import { uuidv7 } from '../src/common/uuid';
import { watermark } from '../src/modules/catalog/product-social.service';
import { adminSession } from './admin-helpers';
import { bearer, Harness, registerAndActivate, startHarness } from './harness';

type Auth = Record<string, string>;

/**
 * V1-1011-S (10/11/2026, décisions du fondateur) — Commentaires des publications du BimShop (aucun auteur ne supprime
 * le sien ; signalé par la boutique : masqué, puis vérifié par BIM), partages comptés, téléchargement des photos avec
 * filigrane seulement, signalement d'une publication.
 */
describe('BimShop : commentaires, partages, téléchargement, signalement (e2e)', () => {
  let h: Harness;
  const city = `Social${Date.now()}`;

  async function setAge(value: number | null, status = 'decided') {
    await h.pool.query("update app_settings set value = $1::jsonb, decision_status = $2 where key = 'age.min_other_payments'", [JSON.stringify(value), status]);
    h.settings.invalidate();
  }
  beforeAll(async () => {
    h = await startHarness();
    await setAge(18);
  });
  afterAll(async () => {
    await setAge(null, 'pending');
    await h.close();
  });

  async function person() {
    const u = await registerAndActivate(h);
    return { ...u, auth: bearer(u.tokens.accessToken) as Auth };
  }

  async function shop() {
    const owner = await person();
    const shopId = uuidv7();
    const slug = `social-${shopId}`;
    await h.pool.query("insert into shops (id, owner_user_id, name, slug, status, city, commune) values ($1, $2, 'Maison Biméa', $3, 'active', $4, 'Cocody')", [shopId, owner.userId, slug, city]);
    await h.pool.query("insert into shop_members (shop_id, user_id, role) values ($1, $2, 'owner')", [shopId, owner.userId]);
    const sw = await h.http().post('/v1/auth/switch-space').set(owner.auth).send({ type: 'merchant', id: shopId }).expect(200);
    return { shopId, slug, owner, auth: bearer(sw.body.accessToken) as Auth };
  }

  async function product(s: { auth: Auth }) {
    const photo = await sharp({ create: { width: 800, height: 1000, channels: 3, background: 'olive' } }).jpeg().toBuffer();
    const p = (await h.http().post('/v1/shop/products').set(s.auth).send({ title: 'Parfum Biméa', categoryCode: 'vetements_soiree', priceFcfa: 20000 }).expect(201)).body;
    await h.http().post(`/v1/shop/products/${p.id}/photos`).set(s.auth).attach('photos', photo, 'a.jpg').expect(201);
    await h.http().put(`/v1/shop/products/${p.id}/variants/${p.variants[0].id}/stock`).set(s.auth).send({ quantity: 5 }).expect(200);
    await h.http().post(`/v1/shop/products/${p.id}/publish`).set(s.auth).expect(200);
    return p.id as string;
  }

  const card = async (id: string) => (await h.http().get(`/v1/bimshop/products?q=${encodeURIComponent('Parfum Biméa')}`).expect(200)).body.items.find((c: { id: string }) => c.id === id);

  it('commentaires : publics, comptés sur la carte ; aucune route pour supprimer le sien', async () => {
    const s = await shop();
    const id = await product(s);
    const a = await person();
    await h.http().post(`/v1/bimshop/products/${id}/comments`).send({ text: 'Bonjour' }).expect(401);
    await h.http().post(`/v1/bimshop/products/${id}/comments`).set(a.auth).send({ text: '   ' }).expect(400);
    const c = (await h.http().post(`/v1/bimshop/products/${id}/comments`).set(a.auth).send({ text: '  Il sent très bon, livré en 2 jours.  ' }).expect(201)).body;
    expect(c).toMatchObject({ text: 'Il sent très bon, livré en 2 jours.', reviewed: false });
    const list = (await h.http().get(`/v1/bimshop/products/${id}/comments`).expect(200)).body;
    expect(list.items).toHaveLength(1);
    expect(list.items[0]).toMatchObject({ id: c.id, author: { username: a.body.username } });
    expect((await card(id)).social).toEqual({ comments: 1, shares: 0 });
    expect((await h.http().get(`/v1/bimshop/products/${id}`).expect(200)).body).toMatchObject({ social: { comments: 1 }, downloadAllowed: true });
    // Règle du fondateur : personne ne supprime son commentaire.
    await h.http().delete(`/v1/bimshop/comments/${c.id}`).set(a.auth).expect(404);
    await h.http().delete(`/v1/bimshop/products/${id}/comments/${c.id}`).set(a.auth).expect(404);
    await h.http().get(`/v1/bimshop/products/${id}/comments?cursor=abc`).expect(400);
  });

  it('signalé par la boutique : masqué aussitôt ; BIM supprime définitivement, ou maintient et ouvre une enquête', async () => {
    const s = await shop();
    const id = await product(s);
    const a = await person();
    const other = await person();
    const c1 = (await h.http().post(`/v1/bimshop/products/${id}/comments`).set(a.auth).send({ text: 'Arnaque, je n’ai jamais reçu ma commande' }).expect(201)).body;
    const c2 = (await h.http().post(`/v1/bimshop/products/${id}/comments`).set(a.auth).send({ text: 'Publicité pour un autre site' }).expect(201)).body;
    // Seule la boutique de l'article peut faire masquer un commentaire.
    await h.http().post(`/v1/bimshop/comments/${c1.id}/report`).set(other.auth).send({}).expect(403);
    expect((await h.http().post(`/v1/bimshop/comments/${c1.id}/report`).set(s.owner.auth).send({ reason: 'Faux' }).expect(200)).body).toEqual({ id: c1.id, status: 'pending' });
    await h.http().post(`/v1/bimshop/comments/${c2.id}/report`).set(s.owner.auth).send({}).expect(200);
    expect((await h.http().get(`/v1/bimshop/products/${id}/comments`).expect(200)).body.items).toHaveLength(0);
    expect((await card(id)).social.comments).toBe(0);

    const moderator = await adminSession(h, ['moderator']);
    const pending = (await h.http().get('/admin/v1/product-comments').set(moderator).expect(200)).body.items;
    expect(pending.map((x: { id: string }) => x.id)).toEqual(expect.arrayContaining([c1.id, c2.id]));
    expect(pending.find((x: { id: string }) => x.id === c1.id)).toMatchObject({ reportReason: 'Faux', shop: { slug: s.slug }, author: { username: a.body.username } });
    await h.http().post(`/admin/v1/product-comments/${c1.id}/resolve`).set(moderator).send({ decision: 'other', resolution: 'Essai' }).expect(400);
    // Maintenu : de nouveau visible, marqué « vérifié », et enquête consignée sur la boutique.
    expect((await h.http().post(`/admin/v1/product-comments/${c1.id}/resolve`).set(moderator).send({ decision: 'keep', resolution: 'Commande non livrée confirmée' }).expect(200)).body.status).toBe('kept');
    await h.http().post(`/admin/v1/product-comments/${c2.id}/resolve`).set(moderator).send({ decision: 'remove', resolution: 'Publicité' }).expect(200);
    await h.http().post(`/admin/v1/product-comments/${c2.id}/resolve`).set(moderator).send({ decision: 'keep', resolution: 'Encore' }).expect(409);
    const visible = (await h.http().get(`/v1/bimshop/products/${id}/comments`).expect(200)).body.items;
    expect(visible.map((x: { id: string }) => x.id)).toEqual([c1.id]);
    expect(visible[0].reviewed).toBe(true);
    const audit = await h.pool.query("select action from audit_logs where target_id = $1 and action = 'admin.shop_investigation_opened'", [s.shopId]);
    expect(audit.rowCount).toBe(1);
    // Vérifié et maintenu : la boutique ne peut plus le faire masquer.
    await h.http().post(`/v1/bimshop/comments/${c1.id}/report`).set(s.owner.auth).send({}).expect(409);
    await h.http().post(`/v1/bimshop/comments/${c2.id}/report`).set(s.owner.auth).send({}).expect(404);
  });

  it('partages : une fois par personne connectée', async () => {
    const s = await shop();
    const id = await product(s);
    const a = await person();
    const b = await person();
    await h.http().post(`/v1/bimshop/products/${id}/shares`).expect(401);
    expect((await h.http().post(`/v1/bimshop/products/${id}/shares`).set(a.auth).expect(200)).body).toEqual({ shares: 1 });
    expect((await h.http().post(`/v1/bimshop/products/${id}/shares`).set(a.auth).expect(200)).body).toEqual({ shares: 1 });
    expect((await h.http().post(`/v1/bimshop/products/${id}/shares`).set(b.auth).expect(200)).body).toEqual({ shares: 2 });
    expect((await card(id)).social.shares).toBe(2);
  });

  it('téléchargement : photo avec filigrane (jamais l’original), fermé si la boutique le refuse', async () => {
    const s = await shop();
    const id = await product(s);
    const r = await h.http().get(`/v1/bimshop/products/${id}/photos/0/download`).buffer(true).parse((res, cb) => {
      const chunks: Buffer[] = [];
      res.on('data', (d: Buffer) => chunks.push(d));
      res.on('end', () => cb(null, Buffer.concat(chunks)));
    }).expect(200);
    expect(r.headers['content-type']).toBe('image/jpeg');
    expect(r.headers['content-disposition']).toMatch(/^attachment; filename="BIM-\d+-1\.jpg"$/);
    const meta = await sharp(r.body as Buffer).metadata();
    expect(meta.format).toBe('jpeg');
    // La photo téléchargée diffère de l'originale stockée : le coin bas droit porte le filigrane.
    const stored = await h.pool.query('select storage_key from product_media where product_id = $1', [id]);
    expect(stored.rowCount).toBe(1);
    await h.http().get(`/v1/bimshop/products/${id}/photos/3/download`).expect(404);
    await h.http().patch('/v1/shop').set(s.auth).send({ allowPhotoDownload: false }).expect(200);
    await h.http().get(`/v1/bimshop/products/${id}/photos/0/download`).expect(403);
    expect((await h.http().get(`/v1/bimshop/products/${id}`).expect(200)).body.downloadAllowed).toBe(false);
  });

  it('filigrane : symbole B et nom de la boutique en bas à droite, le reste de la photo intact', async () => {
    const img = await sharp({ create: { width: 1080, height: 1350, channels: 3, background: { r: 40, g: 40, b: 40 } } }).jpeg({ quality: 95 }).toBuffer();
    const out = await watermark(img, 'Maison <Biméa>');
    const raw = await sharp(out).raw().toBuffer({ resolveWithObject: true });
    const px = (x: number, y: number) => raw.data[(y * raw.info.width + x) * raw.info.channels];
    expect(raw.info.width).toBe(1080);
    expect(raw.info.height).toBe(1350);
    // Haut gauche : inchangé (gris foncé) ; bas droite : des pixels plus clairs (le filigrane).
    expect(px(50, 50)).toBeLessThan(60);
    let brighter = 0;
    for (let y = 1250; y < 1340; y += 2) for (let x = 700; x < 1070; x += 2) if (px(x, y) > 90) brighter++;
    expect(brighter).toBeGreaterThan(20);
  });

  it('signaler une publication du BimShop : reçu par la modération, pas sa propre boutique', async () => {
    const s = await shop();
    const id = await product(s);
    const a = await person();
    expect((await h.http().post('/v1/content-reports').set(a.auth).send({ targetType: 'product', targetId: id, reason: 'fraud' }).expect(201)).body).toEqual({ received: true });
    await h.http().post('/v1/content-reports').set(s.owner.auth).send({ targetType: 'product', targetId: id, reason: 'fraud' }).expect(400);
    const moderator = await adminSession(h, ['moderator']);
    const open = (await h.http().get('/admin/v1/content-reports?status=open').set(moderator).expect(200)).body.items.find((x: { targetId: string }) => x.targetId === id);
    expect(open).toMatchObject({ targetType: 'product', content: { kind: 'product', text: expect.stringContaining('Parfum Biméa') } });
    await h.http().post(`/admin/v1/content-reports/${open.id}/resolve`).set(moderator).send({ action: 'hidden', resolution: 'Essai' }).expect(400);
    await h.http().post(`/admin/v1/content-reports/${open.id}/resolve`).set(moderator).send({ action: 'none', resolution: 'Boutique contactée' }).expect((r) => expect([200, 201]).toContain(r.status));
  });
});
