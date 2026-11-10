import { writeFileSync } from 'node:fs';
import { Client } from 'pg';
import { runMigrations } from '../src/database/migrate';
import { STATE_FILE, testAdminUrl, withDatabase } from './test-db';

/**
 * Crée une base PostgreSQL vierge et dédiée à cette exécution, puis applique toutes les migrations.
 * Les tests e2e tournent donc contre le vrai schéma, contraintes et déclencheurs compris.
 * Prérequis : un PostgreSQL accessible via TEST_DATABASE_ADMIN_URL (défaut : postgres://bim:bim@localhost:5432/postgres).
 */
export default async function globalSetup(): Promise<void> {
  const name = `bim_test_${Date.now()}_${process.pid}`;
  const admin = new Client({ connectionString: testAdminUrl() });
  await admin.connect();
  await admin.query(`create database "${name}"`);
  await admin.end();
  const url = withDatabase(testAdminUrl(), name);
  await runMigrations(url);
  // V1-1011 : la V1 masque plusieurs fonctionnalités (app.features). Les tests e2e les gardent toutes ouvertes pour
  // continuer à les vérifier ; features.e2e-spec.ts vérifie la fermeture.
  const db = new Client({ connectionString: url });
  await db.connect();
  await db.query(`update app_settings set value = '{"feed": true, "stories": true, "reels": true, "lives": true, "coins": true}'::jsonb where key = 'app.features'`);
  await db.end();
  writeFileSync(STATE_FILE, JSON.stringify({ name, url }));
}
