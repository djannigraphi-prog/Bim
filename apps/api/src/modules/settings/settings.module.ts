import { Global, Module } from '@nestjs/common';
import { FeaturesService } from './features';
import { SettingsService } from './settings.service';

@Global()
@Module({ providers: [SettingsService, FeaturesService], exports: [SettingsService, FeaturesService] })
export class SettingsModule {}
