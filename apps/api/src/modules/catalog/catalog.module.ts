import { Module } from '@nestjs/common';
import { BimShopService } from './bimshop.service';
import { BimShopController, MerchantCatalogController, ProductCommentsAdminController, ShopCategoriesController } from './catalog.controller';
import { ProductSocialService } from './product-social.service';
import { MerchantCatalogService } from './merchant-catalog.service';

/** Lot 5 — Catalogue des boutiques (5-B) et BimShop (5-C). */
@Module({
  controllers: [MerchantCatalogController, ShopCategoriesController, BimShopController, ProductCommentsAdminController],
  providers: [MerchantCatalogService, BimShopService, ProductSocialService],
  exports: [MerchantCatalogService, BimShopService],
})
export class CatalogModule {}
