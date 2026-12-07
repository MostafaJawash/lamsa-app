import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/images/image_urls.dart';
import 'package:lamsa_app/core/money/money_format.dart';
import 'package:lamsa_app/core/network/app_env.dart';
import 'package:lamsa_app/core/platform/share_service.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/widgets/app_messenger.dart';
import 'package:lamsa_app/core/widgets/connection_error_view.dart';
import 'package:lamsa_app/core/widgets/share_icon.dart';
import 'package:lamsa_app/core/widgets/state_views.dart';
import 'package:lamsa_app/features/cart/cubit/cart_cubit.dart';
import 'package:lamsa_app/features/catalog/cubit/load_status.dart';
import 'package:lamsa_app/features/catalog/cubit/product_detail_cubit.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/share_text.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';
import 'package:lamsa_app/features/catalog/data/variants.dart';
import 'package:lamsa_app/features/catalog/presentation/categories_screen.dart'
    show ScrollableMessage;
import 'package:lamsa_app/features/catalog/presentation/try_color_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/catalog_art.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/round_thumb.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/sections.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/variant_pickers.dart';
import 'package:lamsa_app/features/favorites/presentation/favorite_button.dart';

class ProductScreen extends StatelessWidget {
  const ProductScreen({required this.slug, super.key});

  final String slug;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          ProductDetailCubit(context.read<CatalogRepository>(), slug)..load(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text(Strings.product),
          actions: const [_ShareAction()],
        ),
        body: const _ProductBody(),
      ),
    );
  }
}

/// The message every product share carries (see [productShareText]), with
/// the store's configured website and social links.
String _shareText(ProductDetail product, Variant? variant) => productShareText(
      product,
      variant,
      siteUrl: AppEnv.siteUrl,
      appUrl: AppEnv.appUrl,
      instagramUrl: AppEnv.instagramUrl,
      facebookUrl: AppEnv.facebookUrl,
    );

/// App bar share button: one action that opens the device's share sheet with
/// the product's message and its own picture.
class _ShareAction extends StatelessWidget {
  const _ShareAction();

  Future<void> _share(BuildContext context, ProductDetailState state) async {
    // iPad anchors the share popover to this button.
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box != null && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
    final product = state.product!;
    final ok = await ShareService.shareProduct(
      _shareText(product, state.variant),
      shareImageUrl(product, state.variant),
      origin: origin,
    );
    if (!ok) showToast(Strings.productShareFailed);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProductDetailCubit, ProductDetailState>(
      builder: (context, state) {
        final ready =
            state.status == LoadStatus.loaded && state.product != null;
        return Builder(
          builder: (context) => IconButton(
            key: const ValueKey('product-share'),
            tooltip: Strings.productShare,
            icon: const ShareIcon(),
            onPressed: ready ? () => _share(context, state) : null,
          ),
        );
      },
    );
  }
}

class _ProductBody extends StatelessWidget {
  const _ProductBody();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ProductDetailCubit>();
    return BlocBuilder<ProductDetailCubit, ProductDetailState>(
      builder: (context, state) {
        switch (state.status) {
          case LoadStatus.loading:
            return const LoadingView(message: Strings.loading);
          case LoadStatus.failed:
            return RefreshIndicator(
              onRefresh: () => cubit.load(refresh: true),
              child: ScrollableMessage(
                child: state.notFound
                    ? const EmptyView(message: Strings.productNotFound)
                    : state.connection
                    ? ConnectionErrorView(
                        onRetry: () => cubit.load(refresh: true),
                      )
                    : ErrorView(
                        message: state.error ?? Strings.productUnavailable,
                        onRetry: () => cubit.load(refresh: true),
                      ),
              ),
            );
          case LoadStatus.loaded:
            return RefreshIndicator(
              onRefresh: () => cubit.load(refresh: true),
              child: _Loaded(state: state),
            );
        }
      },
    );
  }
}

class _Loaded extends StatefulWidget {
  const _Loaded({required this.state});

  final ProductDetailState state;

  @override
  State<_Loaded> createState() => _LoadedState();
}

class _LoadedState extends State<_Loaded> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final product = state.product!;
    final variant = state.variant;
    final price = priceView(product, variant);
    final stock = stockView(product, variant);
    final images = imagesFor(product, variant);
    final c = context.lamsa;
    final theme = Theme.of(context).textTheme;
    final out = stock.status == StockStatus.out;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room under the suggested products so the page does not end abruptly.
      padding: const EdgeInsets.only(bottom: pageBottomSpace),
      children: [
        // Keyed by variant: switching variant restarts at its first image.
        ProductGallery(
          key: ValueKey('gallery-${variant?.id}'),
          images: images,
          fallback: product.image,
        ),
        Padding(
          padding: const EdgeInsets.all(Spacing.pageGutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (product.brand != null)
                InkWell(
                  onTap: () =>
                      context.push(Routes.brandPath(product.brand!.slug)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      product.brand!.name,
                      style: theme.titleSmall!.copyWith(color: c.accent),
                    ),
                  ),
                ),
              Text(product.name, style: theme.headlineSmall),
              const SizedBox(height: Spacing.sm),
              Wrap(
                spacing: Spacing.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  PriceText(
                    price: price.current,
                    compareAt: price.regular,
                    currency: price.currency,
                    large: true,
                  ),
                  if (price.savings != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(Radii.sm),
                      ),
                      child: Text(
                        Strings.productSave(
                          formatAmount(price.savings!, price.currency),
                        ),
                        style: theme.labelMedium!.copyWith(color: c.accent),
                      ),
                    ),
                ],
              ),
              for (final option in product.variantOptions)
                VariantOptionGroup(
                  product: product,
                  option: option,
                  variant: variant,
                  onPick: (key, value) => context
                      .read<ProductDetailCubit>()
                      .selectOption(key, value),
                ),
              if (tryOnShade(product, variant) case final shade?)
                Padding(
                  padding: const EdgeInsets.only(top: Spacing.sm),
                  child: OutlinedButton.icon(
                    key: const ValueKey('try-color'),
                    onPressed: () => startTryColor(
                      context,
                      shades: tryOnShades(product),
                      initial: shade,
                      shareText: _shareText(product, variant),
                      shareImageUrl: shareImageUrl(product, variant),
                    ),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text(Strings.tryColor),
                  ),
                ),
              const SizedBox(height: Spacing.md),
              StockLine(stock: stock),
              if (out)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    Strings.productOutHint,
                    style: theme.bodySmall!.copyWith(color: c.muted),
                  ),
                ),
              const SizedBox(height: Spacing.lg),
              // Keyed by variant: switching variant resets quantity and limits.
              _BuyBar(
                key: ValueKey('buy-${variant?.id}'),
                product: product,
                variant: variant,
                stock: stock,
              ),
              const SizedBox(height: Spacing.xl),
              _Tabs(
                product: product,
                showDetails: _showDetails,
                onChanged: (v) => setState(() => _showDetails = v),
              ),
              if (product.type == ProductType.bundle &&
                  product.items.isNotEmpty)
                _BundleItems(items: product.items),
            ],
          ),
        ),
        _Related(section: state.related),
      ],
    );
  }
}

/// Space under the last section of the product page (56 px).
const pageBottomSpace = Spacing.xxl + Spacing.xl;

/// Swipeable image gallery. With several images it shows previous/next arrows
/// (hidden at the first/last image) and a strip of round thumbnails floating
/// over the bottom of the image. Medium/large renditions are chosen by
/// on-screen size (see `ImageUrls.pick`).
class ProductGallery extends StatefulWidget {
  const ProductGallery({required this.images, required this.fallback, super.key});

  final List<ProductImage> images;

  /// Card image used when the product has no gallery images at all.
  final ImageUrls? fallback;

  /// Thumbnail diameter and its gap from the image's bottom edge.
  static const thumbSize = RoundThumb.diameter;
  static const thumbInset = 12.0;
  static const arrowSize = 40.0;

  @override
  State<ProductGallery> createState() => _ProductGalleryState();
}

class _ProductGalleryState extends State<ProductGallery> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int page) => _controller.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final urls = widget.images.isNotEmpty
        ? [for (final i in widget.images) i.urls]
        : [widget.fallback];
    final many = urls.length > 1;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: urls.length,
            onPageChanged: (p) => setState(() => _page = p),
            itemBuilder: (_, i) => Semantics(
              image: true,
              label: widget.images.isNotEmpty
                  ? (widget.images[i].altText ?? Strings.productImage(i + 1))
                  : null,
              child: CatalogImage(urls: urls[i], fit: BoxFit.contain),
            ),
          ),
          if (many) ...[
            // "Forward" points the same way as everywhere else in this RTL
            // app: left. So the end-side arrow is "next" and the start-side
            // one is "previous". Each is hidden where there is nothing to go to.
            if (_page > 0)
              PositionedDirectional(
                start: Spacing.sm,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _ArrowButton(
                    key: const ValueKey('gallery-prev'),
                    tooltip: Strings.productImagePrev,
                    icon: rtl ? Icons.chevron_right : Icons.chevron_left,
                    onPressed: () => _go(_page - 1),
                  ),
                ),
              ),
            if (_page < urls.length - 1)
              PositionedDirectional(
                end: Spacing.sm,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _ArrowButton(
                    key: const ValueKey('gallery-next'),
                    tooltip: Strings.productImageNext,
                    icon: rtl ? Icons.chevron_left : Icons.chevron_right,
                    onPressed: () => _go(_page + 1),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(
                  bottom: ProductGallery.thumbInset,
                  left: Spacing.lg,
                  right: Spacing.lg,
                ),
                child: DecoratedBox(
                  key: const ValueKey('gallery-thumbs'),
                  decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: .72),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: SizedBox(
                      height: ProductGallery.thumbSize,
                      child: ListView.separated(
                        shrinkWrap: true,
                        scrollDirection: Axis.horizontal,
                        itemCount: urls.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(width: Spacing.sm),
                        itemBuilder: (_, i) => GestureDetector(
                          key: ValueKey('thumb-$i'),
                          onTap: () => _go(i),
                          child: RoundThumb(
                            selected: i == _page,
                            child: CatalogImage(urls: urls[i]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return Material(
      color: c.surface.withValues(alpha: .85),
      shape: const CircleBorder(),
      elevation: 2,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: c.ink),
        constraints: const BoxConstraints.tightFor(
          width: ProductGallery.arrowSize,
          height: ProductGallery.arrowSize,
        ),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.product,
    required this.showDetails,
    required this.onChanged,
  });

  final ProductDetail product;
  final bool showDetails;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final theme = Theme.of(context).textTheme;
    final hasDetails = product.attributes.isNotEmpty;
    final details = showDetails && hasDetails;
    final description = product.description?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(
              value: false,
              label: Text(Strings.productTabDescription),
            ),
            if (hasDetails)
              const ButtonSegment(
                value: true,
                label: Text(Strings.productTabDetails),
              ),
          ],
          selected: {details},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
        const SizedBox(height: Spacing.md),
        if (details)
          for (final a in product.attributes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      a.label,
                      style: theme.bodyMedium!.copyWith(color: c.muted),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(a.display, style: theme.bodyMedium),
                  ),
                ],
              ),
            )
        else
          Text(
            description.isEmpty ? Strings.productNoDescription : description,
            style: theme.bodyMedium!.copyWith(height: 1.7),
          ),
      ],
    );
  }
}

class _BundleItems extends StatelessWidget {
  const _BundleItems({required this.items});

  final List<BundleItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(Strings.productBundleTitle, style: theme.titleLarge),
          const SizedBox(height: Spacing.sm),
          for (final item in items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => context.push(Routes.productPath(item.product.slug)),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.md),
                child: SizedBox.square(
                  dimension: 56,
                  child: CatalogImage(urls: item.product.image),
                ),
              ),
              title: Text(item.product.name),
              subtitle: item.variantLabel == null ? null : Text(item.variantLabel!),
              trailing: Text(
                Strings.bundleQuantity(item.quantity),
                style: theme.titleSmall!.copyWith(color: c.muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _Related extends StatelessWidget {
  const _Related({required this.section});

  final Section<List<ProductCard>> section;

  @override
  Widget build(BuildContext context) {
    final items = section.data ?? const <ProductCard>[];
    // Related is a bonus: nothing is shown when empty or failed.
    if (!section.isLoading && items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: Strings.productRelated),
        if (section.isLoading) const RailSkeleton() else ProductRail(products: items),
      ],
    );
  }
}

/// Quantity stepper, "أضِف إلى السلة" and the heart. Works for guests and
/// signed-in users (the cart cubit picks where the cart lives). The quantity
/// respects the backend's low-stock count; an `INSUFFICIENT_STOCK` answer
/// clamps it to what is left, and a sold-out item disables the button for
/// real (not for "not built yet").
class _BuyBar extends StatefulWidget {
  const _BuyBar({
    required this.product,
    required this.variant,
    required this.stock,
    super.key,
  });

  final ProductDetail product;
  final Variant? variant;
  final StockView stock;

  @override
  State<_BuyBar> createState() => _BuyBarState();
}

class _BuyBarState extends State<_BuyBar> {
  int _qty = 1;

  /// What the backend last said is left for this item (0: nothing).
  int? _limit;
  bool _adding = false;

  Future<void> _add() async {
    setState(() => _adding = true);
    final router = GoRouter.maybeOf(context);
    final error = await context.read<CartCubit>().add(
          productId: widget.product.id,
          variantId: widget.variant?.id,
          quantity: _qty,
          slug: widget.product.slug,
        );
    if (!mounted) return;
    setState(() {
      _adding = false;
      if (error?.code == 'OUT_OF_STOCK') _limit = 0;
      if (error?.code == 'INSUFFICIENT_STOCK' && error?.available != null) {
        _limit = error!.available;
        _qty = _qty.clamp(1, _limit! < 1 ? 1 : _limit!);
      }
    });
    if (error != null) {
      showToast(error.text);
      return;
    }
    showToast(
      Strings.toastCartAdded,
      actionLabel: Strings.toastCartAction,
      onAction: router == null ? null : () => router.go(Routes.cart),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final out = widget.stock.status == StockStatus.out || _limit == 0;
    final max = (_limit != null && _limit! > 0 ? _limit! : maxQuantity(widget.stock))
        .clamp(1, maxQuantity(widget.stock));
    final qty = _qty.clamp(1, max);
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: c.line),
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: Strings.quantityLess,
                icon: const Icon(Icons.remove),
                onPressed: out || qty <= 1 ? null : () => setState(() => _qty = qty - 1),
              ),
              Text('$qty', style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                tooltip: Strings.quantityMore,
                icon: const Icon(Icons.add),
                onPressed: out || qty >= max ? null : () => setState(() => _qty = qty + 1),
              ),
            ],
          ),
        ),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: FilledButton(
            // Disabled only for real state (sold out), never for a missing feature.
            onPressed: out || _adding ? null : _add,
            child: _adding
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : Text(out ? Strings.productOut : Strings.productAddToCart),
          ),
        ),
        const SizedBox(width: Spacing.md),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: c.line),
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: FavoriteButton(
            productId: widget.product.id,
            slug: widget.product.slug,
            size: 24,
            overlay: false,
          ),
        ),
      ],
    );
  }
}
