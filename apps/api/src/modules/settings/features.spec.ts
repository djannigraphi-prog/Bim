import { featureOfPath, readFeatures } from './features';

describe('Interrupteurs de fonctionnalités (V1-1011)', () => {
  it('rattache chaque route à sa fonctionnalité, sans faux positif', () => {
    expect(featureOfPath('/v1/feed?tab=for_you')).toBe('feed');
    expect(featureOfPath('/v1/posts/123/likes')).toBe('feed');
    expect(featureOfPath('/v1/stories')).toBe('stories');
    expect(featureOfPath('/v1/reels/abc')).toBe('reels');
    expect(featureOfPath('/v1/shop/lives')).toBe('lives');
    expect(featureOfPath('/v1/lives/1/state')).toBe('lives');
    expect(featureOfPath('/v1/wallet/withdrawals')).toBe('coins');
    expect(featureOfPath('/v1/coins/gifts')).toBe('coins');
    for (const p of ['/v1/projects', '/v1/bimshop/products', '/v1/shop/orders', '/v1/postsx', '/v1/me', '/admin/v1/withdrawals', '/v1/premium']) {
      expect([p, featureOfPath(p)]).toEqual([p, null]);
    }
  });

  it('réglage absent ou illisible : tout reste ouvert ; seul false ferme', () => {
    expect(readFeatures(null)).toEqual({ feed: true, stories: true, reels: true, lives: true, coins: true });
    expect(readFeatures({ feed: false, lives: 'non' })).toEqual({ feed: false, stories: true, reels: true, lives: true, coins: true });
  });
});
