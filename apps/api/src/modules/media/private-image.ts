/// <reference types="multer" />
import sharp, { Metadata, OutputInfo } from 'sharp';
import { Errors } from '../../common/errors';

const ACCEPTED = ['image/jpeg', 'image/png', 'image/webp'];
const REAL_FORMATS = ['jpeg', 'png', 'webp'];
/** Taille maximale d'une image à décoder (protection de la mémoire du serveur) : 50 mégapixels. */
const MAX_PIXELS = 50_000_000;

export interface PrivateImage {
  data: Buffer;
  width: number;
  height: number;
  bytes: number;
}

/**
 * Contrôle et ré-encode une image envoyée par une personne (photos de projet, pièces jointes des signalements).
 * Le fichier est réécrit en JPEG (orientation corrigée, 1600 px au plus) : les métadonnées, dont la position GPS,
 * ne sont jamais conservées. `field` est le nom du champ renvoyé dans les erreurs de validation.
 */
/**
 * V1-1011-S (10/11/2026, décision du fondateur) — Une publication du BimShop garde son format d'origine (portrait,
 * carré, affiche, paysage) : jamais de recadrage qui détruit la composition. Seuls les formats extrêmes sont ramenés
 * aux bornes : 9:16 (portrait le plus haut) à 1,91:1 (paysage le plus large, comme le fil Instagram).
 * (Avant : carré ou portrait seulement, 2:3 à 1:1, décision du 19/10/2026.)
 */
export const PRODUCT_ASPECT = { min: 9 / 16, max: 1.91 } as const;

/** Taille finale (1600 px au plus, jamais agrandie) et recadrage éventuel pour rester dans les bornes du rapport. */
export function cropTarget(width: number, height: number, aspect?: { min: number; max: number }, maxSide = 1600) {
  let w = width;
  let h = height;
  if (aspect) {
    const r = w / h;
    if (r > aspect.max) w = Math.round(h * aspect.max);
    else if (r < aspect.min) h = Math.round(w / aspect.min);
  }
  const scale = Math.min(1, maxSide / Math.max(w, h));
  return { width: Math.max(1, Math.round(w * scale)), height: Math.max(1, Math.round(h * scale)), cropped: w !== width || h !== height };
}

export async function encodePrivateImage(file: Express.Multer.File | undefined, maxMb: number, field: string, aspect?: { min: number; max: number }): Promise<PrivateImage> {
  if (!file) throw Errors.validation({ fields: { [field]: ['Image manquante.'] } });
  if (file.size > maxMb * 1024 * 1024) throw Errors.validation({ fields: { [field]: [`Image trop lourde (${maxMb} Mo au plus).`] } });
  if (!ACCEPTED.includes(file.mimetype)) throw Errors.validation({ fields: { [field]: ['Formats acceptés : JPEG, PNG, WebP.'] } });
  // Le type annoncé vient du client : on vérifie le contenu réel avant tout décodage (pas de SVG, TIFF… audit A-14).
  let format: string | undefined;
  let meta: Metadata;
  // Image au-delà de la limite de pixels : « trop grande », et non « illisible » (sharp la refuse dès l'en-tête).
  const tooBig = () => Errors.validation({ fields: { [field]: [`Image trop grande (${MAX_PIXELS / 1_000_000} mégapixels au plus).`] } });
  try {
    meta = await sharp(file.buffer, { limitInputPixels: MAX_PIXELS }).metadata();
    format = meta.format;
  } catch (e) {
    if (e instanceof Error && /pixel limit/i.test(e.message)) throw tooBig();
    throw Errors.validation({ fields: { [field]: ['Image illisible.'] } });
  }
  if (!format || !REAL_FORMATS.includes(format)) throw Errors.validation({ fields: { [field]: ['Formats acceptés : JPEG, PNG, WebP.'] } });
  if ((meta.width ?? 0) * (meta.height ?? 0) > MAX_PIXELS) throw tooBig();
  let out: { data: Buffer; info: OutputInfo };
  // Dimensions telles qu'affichées (orientation EXIF 5 à 8 : image tournée d'un quart de tour).
  const turned = (meta.orientation ?? 1) >= 5;
  const shown = { width: (turned ? meta.height : meta.width) ?? 0, height: (turned ? meta.width : meta.height) ?? 0 };
  const target = aspect && shown.width > 0 && shown.height > 0 ? cropTarget(shown.width, shown.height, aspect) : null;
  try {
    out = await sharp(file.buffer, { failOn: 'error', limitInputPixels: MAX_PIXELS })
      .rotate()
      // Recadrage centré sur la partie la plus intéressante de l'image (« attention » : visages, contrastes).
      .resize(target?.cropped ? { width: target.width, height: target.height, fit: 'cover', position: sharp.strategy.attention } : { width: 1600, height: 1600, fit: 'inside', withoutEnlargement: true })
      // Transparence (PNG détouré, capture) posée sur du blanc : le JPEG n'a pas de transparence et la rendrait noire.
      .flatten({ background: '#ffffff' })
      .jpeg({ quality: 82, mozjpeg: true })
      .toBuffer({ resolveWithObject: true });
  } catch (e) {
    if (e instanceof Error && /pixel limit/i.test(e.message)) throw tooBig();
    throw Errors.validation({ fields: { [field]: ['Image illisible.'] } });
  }
  return { data: out.data, width: out.info.width, height: out.info.height, bytes: out.data.length };
}
