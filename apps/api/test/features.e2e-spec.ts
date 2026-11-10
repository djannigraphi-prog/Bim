import { bearer, Harness, registerAndActivate, startHarness } from './harness';

/** V1-1011 — V1 « Projet + BimShop » : fonctionnalités masquées par l'interrupteur app.features, sans rien supprimer. */
describe('Fonctionnalités ouvertes ou masquées (e2e)', () => {
  let h: Harness;
  const ALL_OPEN = { feed: true, stories: true, reels: true, lives: true, coins: true };
  async function setFeatures(value: Record<string, boolean>) {
    await h.pool.query("update app_settings set value = $1::jsonb where key = 'app.features'", [JSON.stringify(value)]);
    h.settings.invalidate();
  }
  beforeAll(async () => {
    h = await startHarness();
  });
  afterAll(async () => {
    await setFeatures(ALL_OPEN);
    await h.close();
  });

  it('configuration publique : fonctionnalités et canaux d’envoi des codes', async () => {
    const body = (await h.http().get('/v1/app/config').expect(200)).body;
    expect(body.features).toEqual(ALL_OPEN);
    expect(body.verification).toEqual({ sms: true, email: true });
  });

  it('V1 : fil, stories, Reels, Lives et pièces fermés (404 FEATURE_DISABLED) ; projets, BimShop et messages ouverts ; réouverture', async () => {
    const u = await registerAndActivate(h);
    const auth = bearer(u.tokens.accessToken);
    await setFeatures({ feed: false, stories: false, reels: false, lives: false, coins: false });
    expect((await h.http().get('/v1/app/config').expect(200)).body.features).toEqual({ feed: false, stories: false, reels: false, lives: false, coins: false });
    for (const path of ['/v1/feed', '/v1/stories', '/v1/reels', '/v1/lives', '/v1/wallet']) {
      const res = await h.http().get(path).set(auth);
      expect([path, res.status, res.body.error?.code ?? res.body.code]).toEqual([path, 404, 'FEATURE_DISABLED']);
    }
    for (const path of ['/v1/projects', '/v1/bimshop/products', '/v1/conversations', '/v1/me']) {
      const res = await h.http().get(path).set(auth);
      expect([path, res.status]).not.toEqual([path, 404]);
    }
    await setFeatures(ALL_OPEN);
    await h.http().get('/v1/feed').set(auth).expect(200);
  });
});

describe('V1 sans SMS : codes de confirmation par e-mail (e2e)', () => {
  let h: Harness;
  beforeAll(async () => {
    h = await startHarness({ SMS_PROVIDER: 'none' });
  });
  afterAll(async () => {
    await h.close();
  });

  it('inscription avec téléphone et e-mail : le code part par e-mail ; configuration publique sms=false', async () => {
    expect((await h.http().get('/v1/app/config').expect(200)).body.verification).toEqual({ sms: false, email: true });
    const email = `awa.${Date.now()}@exemple.ci`;
    const u = await registerAndActivate(h, { email });
    expect(u.destination).toBe(email);
  });
});
