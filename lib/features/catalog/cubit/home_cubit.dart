import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/features/catalog/cubit/load_status.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/list_filters.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';

/// Slug of the "gift boxes" category behind the home gifts tab. Taken from
/// the backend's category data (`علبة هدايا`); the tab's label is read from
/// that category's own name, so renaming it needs no app change.
const giftsCategorySlug = 'demo-gifts';

/// The gifts tab label: the category's own name once known, else null (the
/// view falls back to a static label). A failed lookup is never an error.
final class GiftsLabelCubit extends Cubit<String?> {
  GiftsLabelCubit(this._repo) : super(null);

  final CatalogRepository _repo;

  Future<void> load() async {
    try {
      final c = await _repo.category(giftsCategorySlug);
      if (!isClosed && c.name.trim().isNotEmpty) emit(c.name);
    } on Object {
      // Keep the fallback label.
    }
  }
}

/// How many best sellers the home rail asks for (the endpoint is capped at 24).
const bestSellersLimit = 8;

final class HomeState extends Equatable {
  const HomeState({
    this.banners = const Section.loading(),
    this.newArrivals = const Section.loading(),
    this.bestSellers = const Section.loading(),
    this.onSale = const Section.loading(),
    this.gifts = const Section.loading(),
    this.brands = const Section.loading(),
  });

  final Section<List<HomeBanner>> banners;
  final Section<List<ProductCard>> newArrivals;
  final Section<List<ProductCard>> bestSellers;
  final Section<List<ProductCard>> onSale;
  final Section<List<ProductCard>> gifts;
  final Section<List<Brand>> brands;

  HomeState copyWith({
    Section<List<HomeBanner>>? banners,
    Section<List<ProductCard>>? newArrivals,
    Section<List<ProductCard>>? bestSellers,
    Section<List<ProductCard>>? onSale,
    Section<List<ProductCard>>? gifts,
    Section<List<Brand>>? brands,
  }) => HomeState(
    banners: banners ?? this.banners,
    newArrivals: newArrivals ?? this.newArrivals,
    bestSellers: bestSellers ?? this.bestSellers,
    onSale: onSale ?? this.onSale,
    gifts: gifts ?? this.gifts,
    brands: brands ?? this.brands,
  );

  @override
  List<Object?> get props => [banners, newArrivals, bestSellers, onSale, gifts, brands];

  /// Every product-bearing section failed because the backend was unreachable
  /// (the banners always have a built-in fallback, so they do not count).
  bool get allConnectionFailed => [
    newArrivals,
    bestSellers,
    onSale,
    brands,
  ].every((s) => s.isFailed && s.connection);
}

/// The home screen. Every section loads and fails on its own, so one slow or
/// broken endpoint never blanks the screen.
final class HomeCubit extends Cubit<HomeState> {
  HomeCubit(this._repo) : super(const HomeState());

  final CatalogRepository _repo;

  /// Loads every section. With [refresh] (pull-to-refresh) the cache is
  /// skipped and current content stays visible until the new data arrives.
  /// Completes when all sections are done.
  Future<void> load({bool refresh = false}) {
    if (!refresh) emit(const HomeState());
    return Future.wait([
      _run(_repo.banners(refresh: refresh), (s) => state.copyWith(banners: s)),
      _run(
        _repo
            .products(
              const NewScope(),
              ListFilters.empty,
              pageSize: railSize,
              refresh: refresh,
            )
            .then((r) => r.page.items),
        (s) => state.copyWith(newArrivals: s),
      ),
      _run(
        _repo.bestSellers(limit: bestSellersLimit, refresh: refresh),
        (s) => state.copyWith(bestSellers: s),
      ),
      _run(
        _repo
            .products(
              const SaleScope(),
              ListFilters.empty,
              pageSize: railSize,
              refresh: refresh,
            )
            .then((r) => r.page.items),
        (s) => state.copyWith(onSale: s),
      ),
      _run(
        _repo
            .products(
              const CategoryScope(giftsCategorySlug),
              ListFilters.empty,
              pageSize: railSize,
              refresh: refresh,
            )
            .then((r) => r.page.items),
        (s) => state.copyWith(gifts: s),
      ),
      _run(_repo.brands(refresh: refresh), (s) => state.copyWith(brands: s)),
    ]);
  }

  Future<void> _run<T>(
    Future<T> request,
    HomeState Function(Section<T>) apply,
  ) async {
    try {
      final data = await request;
      if (!isClosed) emit(apply(Section.loaded(data)));
    } on Object catch (e) {
      if (!isClosed) {
        emit(
          apply(
            Section.failed(messageOf(e), connection: isConnectionFailure(e)),
          ),
        );
      }
    }
  }
}
