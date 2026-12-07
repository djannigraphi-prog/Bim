import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { LoggerModule } from 'nestjs-pino';
import { APP_CONFIG, AppConfig } from './config/config';
import { ConfigModule } from './config/config.module';
import { DatabaseModule } from './database/database.module';
import { AdminModule } from './modules/admin/admin.module';
import { AgePolicyModule } from './modules/age-policy/age-policy.module';
import { AppVersionModule } from './modules/app-version/app-version.module';
import { AuditModule } from './modules/audit/audit.module';
import { AuthModule } from './modules/auth/auth.module';
import { DeliveryModule } from './modules/delivery/delivery.module';
import { HealthModule } from './modules/health/health.module';
import { MediaModule } from './modules/media/media.module';
import { InterestsModule } from './modules/interests/interests.module';
import { MaintenanceModule } from './modules/maintenance/maintenance.module';
import { NotificationsModule } from './modules/notifications/notifications.module';
import { PeniModule } from './modules/peni/peni.module';
import { SocialModule } from './modules/social/social.module';
import { MerchantsModule } from './modules/merchants/merchants.module';
import { CatalogModule } from './modules/catalog/catalog.module';
import { OffersModule } from './modules/offers/offers.module';
import { MessagingModule } from './modules/messaging/messaging.module';
import { ShopTeamModule } from './modules/shop-team/shop-team.module';
import { ProjectsModule } from './modules/projects/projects.module';
import { SettingsModule } from './modules/settings/settings.module';
import { SpacesModule } from './modules/spaces/spaces.module';
import { TariffsModule } from './modules/tariffs/tariffs.module';
import { OrdersModule } from './modules/orders/orders.module';
import { CouriersModule } from './modules/couriers/couriers.module';
import { WalletModule } from './modules/wallet/wallet.module';
import { LivesModule } from './modules/lives/lives.module';
import { DemoModule } from './modules/demo/demo.module';
import { FeatureGuard } from './modules/settings/features';

/**
 * Monolithe modulaire : un module par domaine. Les modules transverses (configuration, base, réglages, audit,
 * envoi des messages, politique d'âge, espaces) sont globaux ; les modules métier n'importent jamais un contrôleur d'un autre.
 * Les lots suivants ajouteront ici : reminders, peni, social, catalog, orders, deliveries, payments, wallet, live, messaging…
 */
function hasPinoPretty(): boolean {
  try {
    require.resolve('pino-pretty');
    return true;
  } catch {
    return false;
  }
}

@Module({
  imports: [
    ConfigModule,
    LoggerModule.forRootAsync({
      inject: [APP_CONFIG],
      useFactory: (cfg: AppConfig) => ({
        pinoHttp: {
          level: cfg.LOG_LEVEL,
          // Journaux structurés (JSON) ; jamais d'en-tête d'autorisation, de mot de passe ni de code dans les journaux.
          redact: {
            paths: ['req.headers.authorization', 'req.headers["x-step-up-token"]', 'req.headers.cookie', 'req.body.password', 'req.body.newPassword', 'req.body.code', 'req.body.refreshToken', 'req.body.loginToken', 'req.body.secret'],
            censor: '[masqué]',
          },
          // Journaux lisibles en développement, si pino-pretty est installé (absent de l'image de démonstration).
          transport: cfg.NODE_ENV === 'development' && hasPinoPretty() ? { target: 'pino-pretty', options: { singleLine: true } } : undefined,
          autoLogging: cfg.NODE_ENV !== 'test',
        },
      }),
    }),
    ThrottlerModule.forRootAsync({
      inject: [APP_CONFIG],
      useFactory: (cfg: AppConfig) => ({
        throttlers: [{ name: 'default', ttl: 60_000, limit: 120 }],
        skipIf: () => !cfg.HTTP_THROTTLE_ENABLED,
      }),
    }),
    DatabaseModule,
    SettingsModule,
    AppVersionModule,
    AuditModule,
    DeliveryModule,
    AgePolicyModule,
    SpacesModule,
    HealthModule,
    InterestsModule,
    AuthModule,
    MediaModule,
    ProjectsModule,
    NotificationsModule,
    MaintenanceModule,
    PeniModule,
    SocialModule,
    WalletModule,
    LivesModule,
    DemoModule,
    MerchantsModule,
    CatalogModule,
    OffersModule,
    MessagingModule,
    ShopTeamModule,
    TariffsModule,
    OrdersModule,
    CouriersModule,
    AdminModule,
  ],
  providers: [{ provide: APP_GUARD, useClass: ThrottlerGuard }, { provide: APP_GUARD, useClass: FeatureGuard }],
})
export class AppModule {}
