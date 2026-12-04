import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/features/cart/cubit/cart_cubit.dart';
import 'package:lamsa_app/features/cart/data/guest_store.dart';
import 'package:lamsa_app/features/orders/cubit/orders_cubits.dart';
import 'package:lamsa_app/features/orders/data/models/order_models.dart';

import '../auth/auth_fakes.dart';
import '../cart/cart_fakes.dart';
import '../orders/orders_fakes.dart';

class _SlowDetailApi extends FakeOrdersApi {
  final replies = <Completer<OrderDetail>>[];

  @override
  Future<OrderDetail> detail(int id) {
    final c = Completer<OrderDetail>();
    replies.add(c);
    return c.future;
  }
}

void main() {
  group('OrdersCubit.applyLive', () {
    test('patches only the matching row and leaves the rest alone', () async {
      final api = FakeOrdersApi()..all = [orderSummary(1), orderSummary(2)];
      final cubit = OrdersCubit(api);
      await cubit.load();
      cubit.applyLive(2, 'shipped', 'في الطريق إليك');
      expect(cubit.state.items[0].statusLabel, 'قيد المراجعة');
      expect(cubit.state.items[1].status, 'shipped');
      expect(cubit.state.items[1].statusLabel, 'في الطريق إليك');
      expect(cubit.state.items[1].totals, orderSummary(2).totals);
      await cubit.close();
    });

    test('does nothing for an unknown order, an unchanged status or before load', () async {
      final api = FakeOrdersApi()..all = [orderSummary(1)];
      final cubit = OrdersCubit(api);
      final states = <OrdersState>[];
      cubit.stream.listen(states.add);
      cubit.applyLive(1, 'shipped', 'x');
      await cubit.load();
      await Future<void>.delayed(Duration.zero);
      states.clear();
      cubit
        ..applyLive(99, 'shipped', 'x')
        ..applyLive(1, 'pending', 'قيد المراجعة');
      await Future<void>.delayed(Duration.zero);
      expect(states, isEmpty);
      await cubit.close();
    });
  });

  group('OrderDetailCubit.applyLive and load ordering', () {
    OrderDetailCubit make(FakeOrdersApi api) {
      final session = makeSession();
      return OrderDetailCubit(
        api,
        7,
        CartCubit(api: FakeCartApi(FakeShop([])), store: MemoryGuestStore(), session: session),
      );
    }

    test('patches status and label; only a pending order stays cancellable', () {
      final cubit = make(FakeOrdersApi())..seed(orderDetail());
      cubit.applyLive('preparing', 'قيد التجهيز');
      expect(cubit.state.order!.status, 'preparing');
      expect(cubit.state.order!.statusLabel, 'قيد التجهيز');
      expect(cubit.state.order!.canCancel, isFalse);
      expect(cubit.state.order!.items, orderDetail().items);
      expect(cubit.state.order!.timeline, orderDetail().timeline);
    });

    test('is ignored while loading or after an error', () {
      final cubit = make(FakeOrdersApi());
      cubit.applyLive('shipped', 'x');
      expect(cubit.state.order, isNull);
    });

    test('an older refetch cannot overwrite a newer one', () async {
      final api = _SlowDetailApi();
      final cubit = make(api)..seed(orderDetail());
      final first = cubit.load(refresh: true);
      final second = cubit.load(refresh: true);
      api.replies[1].complete(orderDetail(status: 'shipped', statusLabel: 'newer', canCancel: false));
      await second;
      api.replies[0].complete(orderDetail());
      await first;
      expect(cubit.state.order!.statusLabel, 'newer');
    });
  });
}
