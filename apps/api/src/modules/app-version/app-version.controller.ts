import { Controller, Get } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../auth/auth.decorators';
import { DeliveryService } from '../delivery/delivery.service';
import { FeaturesService } from '../settings/features';
import { AppVersionGuard } from './app-version.guard';

@ApiTags('Application')
@Controller('v1/app')
export class AppVersionController {
  constructor(
    private readonly guard: AppVersionGuard,
    private readonly features: FeaturesService,
    private readonly delivery: DeliveryService,
  ) {}

  @Public()
  @Get('config')
  @ApiOperation({ summary: 'Versions de l’app (recommandée, minimale), fonctionnalités ouvertes (V1-1011) et canaux d’envoi des codes disponibles' })
  async config() {
    return {
      minVersion: { android: await this.guard.minimum('android'), ios: await this.guard.minimum('ios') },
      recommendedVersion: { android: await this.guard.recommended('android'), ios: await this.guard.recommended('ios') },
      features: await this.features.all(),
      verification: { sms: this.delivery.isAvailable('phone'), email: this.delivery.isAvailable('email') },
    };
  }
}
