import { CanActivate, ExecutionContext, HttpStatus, Injectable } from '@nestjs/common';
import { AppError } from '../../common/errors';
import { SettingsService } from './settings.service';

/**
 * V1 « Projet + BimShop » (V1-1011) : interrupteurs par fonctionnalité, réglage `app.features` (true = ouverte).
 * Une fonctionnalité fermée est invisible dans l'app (GET /v1/app/config) et refusée par le serveur. Rien n'est
 * supprimé : la rouvrir dans l'administration suffit. Clé absente ou réglage illisible : ouverte (rien de cassé).
 */
export const FEATURES = ['feed', 'stories', 'reels', 'lives', 'coins'] as const;
export type Feature = (typeof FEATURES)[number];

/** Routes de chaque fonctionnalité (préfixes de chemin). */
export const FEATURE_ROUTES: Record<Feature, string[]> = {
  feed: ['/v1/feed', '/v1/posts', '/v1/comments'],
  stories: ['/v1/stories'],
  reels: ['/v1/reels'],
  lives: ['/v1/lives', '/v1/shop/lives'],
  coins: ['/v1/coins', '/v1/wallet'],
};

export function featureOfPath(path: string): Feature | null {
  const p = path.split('?')[0].replace(/\/+$/, '');
  for (const f of FEATURES) {
    if (FEATURE_ROUTES[f].some((prefix) => p === prefix || p.startsWith(`${prefix}/`))) return f;
  }
  return null;
}

export function readFeatures(value: unknown): Record<Feature, boolean> {
  const v = value && typeof value === 'object' ? (value as Record<string, unknown>) : {};
  return Object.fromEntries(FEATURES.map((f) => [f, v[f] !== false])) as Record<Feature, boolean>;
}

@Injectable()
export class FeaturesService {
  constructor(private readonly settings: SettingsService) {}

  async all(): Promise<Record<Feature, boolean>> {
    return readFeatures((await this.settings.get<Record<string, boolean>>('app.features'))?.value);
  }
}

@Injectable()
export class FeatureGuard implements CanActivate {
  constructor(private readonly features: FeaturesService) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    if (ctx.getType() !== 'http') return true;
    const req = ctx.switchToHttp().getRequest<{ originalUrl?: string; url?: string }>();
    const feature = featureOfPath(req.originalUrl ?? req.url ?? '');
    if (!feature) return true;
    if ((await this.features.all())[feature]) return true;
    throw new AppError('FEATURE_DISABLED', "Cette fonctionnalité n'est pas encore ouverte.", HttpStatus.NOT_FOUND, { feature });
  }
}
