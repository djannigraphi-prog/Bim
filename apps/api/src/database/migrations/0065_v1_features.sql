-- V1 « Projet + BimShop » (décision du fondateur et de son équipe, 10/11/2026) : la première version publiée se
-- concentre sur deux parcours. Les autres fonctionnalités sont masquées, pas supprimées : un interrupteur par
-- fonctionnalité, modifiable dans l'administration (true = ouverte). Fermée : invisible dans l'app et refusée par le
-- serveur (FEATURE_DISABLED).
INSERT INTO app_settings (key, value, description, decision_status, decision_ref, updated_by) VALUES
  ('app.features',
   '{"feed": false, "stories": false, "reels": false, "lives": false, "coins": false}',
   'Fonctionnalités ouvertes (true) ou masquées (false) : fil d''actualité et publications, stories, Reels, Lives, pièces. V1 : Projet + BimShop seulement',
   'decided', 'V1-1011', 'migration')
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, decision_status = EXCLUDED.decision_status, decision_ref = EXCLUDED.decision_ref, updated_at = now(), updated_by = 'migration';

-- V1 : Premium est masqué, donc « Recommandé pour toi » (articles BimShop liés à l'objectif) s'ouvre à tous les
-- projets. true = réservé aux projets Premium (comportement d'origine).
INSERT INTO app_settings (key, value, description, decision_status, decision_ref, updated_by) VALUES
  ('offers.recommendations_premium_only', 'false',
   'Réserver « Recommandé pour toi » aux projets Premium (true) ou l''ouvrir à tous les projets (false)',
   'decided', 'V1-1011', 'migration')
ON CONFLICT (key) DO NOTHING;
