import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/money/money_format.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/account/data/models/address_models.dart';
import 'package:lamsa_app/features/cart/data/models/cart_models.dart';
import 'package:lamsa_app/features/orders/data/models/order_models.dart';

import 'flow_harness.dart';
import 'orders_fakes.dart';

Finder money(String amount, String currency) => find.text(formatAmount(amount, currency));

Finder navTab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  group('checkout', () {
    testWidgets('the cart button opens checkout: address, the backend quote, COD, totals per currency', (tester) async {
      final f = await AppFlow.launch(tester);
      await tester.tap(navTab(Strings.cart));
      await tester.pumpAndSettle();
      await tapText(tester, tapTarget(Strings.checkoutTitle));

      expect(find.text(Strings.checkoutAddress), findsOneWidget);
      expect(find.text('دمشق'), findsWidgets); // the default address
      expect(find.text('توصيل دمشق'), findsOneWidget); // the only valid method
      expect(find.text(Strings.checkoutCod), findsOneWidget);
      // Totals are the quote's, one line per currency, never combined.
      expect(money('115000.00', 'SYP'), findsWidgets);
      expect(money('8.50', 'USD'), findsWidgets);
      expect(find.textContaining('115008'), findsNothing);
      expect(f.cartApi.asked.last, 'damascus');
      expect(tester.widget<FilledButton>(tapTarget(Strings.checkoutConfirm)).onPressed, isNotNull);
    });

    testWidgets('happy path: one order with the derived key, then the confirmation and the order', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.placeScript.add(orderDetail());
      f.orders.detailsById[7] = orderDetail();
      await f.open(tester, Routes.checkout);
      await typeInto(tester, Strings.checkoutNotes, 'اتصل قبل الوصول');

      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(f.orders.placeCalls, 1);
      final r = f.orders.requests.single;
      expect(r.deliveryMethodCode, 'damascus_courier');
      expect(r.addressId, 1);
      expect(r.expectedTotals, {'SYP': '115000.00', 'USD': '8.50'});
      expect(r.customerNotes, 'اتصل قبل الوصول');
      expect(f.orders.keys.single.length, 43);

      expect(find.text(Strings.successTitle), findsWidgets); // bar and body
      expect(find.textContaining('#7'), findsOneWidget);
      await tapText(tester, tapTarget(Strings.successTrack));
      expect(find.text(Strings.orderNumber(7)), findsOneWidget); // the order screen
    });

    testWidgets('a courier fee above zero is shown as the real fee, never as a trial or free', (tester) async {
      final f = await AppFlow.launch(tester);
      await f.open(tester, Routes.checkout);
      expect(find.text('${Strings.checkoutDeliveryFee} ${formatAmount('15000.00', 'SYP')}'), findsOneWidget);
      expect(money('15000.00', 'SYP'), findsOneWidget); // the summary row
      expect(find.text(Strings.checkoutFree), findsNothing);
      expect(find.textContaining('تجريبي'), findsNothing);
    });

    testWidgets('a courier fee of exactly zero reads "free delivery" instead of a number', (tester) async {
      final cartApi = CheckoutCartApi()
        ..build = (g) {
          final base = checkoutCart(governorate: g);
          return Cart(
            lines: base.lines,
            itemsCount: base.itemsCount,
            linesCount: base.linesCount,
            subtotals: base.subtotals,
            totals: base.totals,
            canCheckout: true,
            deliveryQuotes: const [
              DeliveryQuote(
                code: 'damascus_courier',
                name: 'توصيل دمشق',
                currency: 'SYP',
                fee: '0.00',
                isFree: true,
                totals: [
                  CurrencyAmount(currency: 'SYP', amount: '100000.00'),
                  CurrencyAmount(currency: 'USD', amount: '8.50'),
                ],
              ),
            ],
          );
        };
      final f = await AppFlow.launch(tester, cartApi: cartApi);
      await f.open(tester, Routes.checkout);
      expect(find.text(Strings.checkoutFree), findsWidgets); // the card and the summary row
      expect(find.textContaining(Strings.checkoutDeliveryFee), findsNothing);
      expect(money('0.00', 'SYP'), findsNothing);
    });

    testWidgets('a province address shows province shipping with the paid-to-carrier note', (tester) async {
      final f = await AppFlow.launch(tester, addressList: [addr(1, governorate: 'aleppo', isDefault: true)]);
      await f.open(tester, Routes.checkout);
      expect(f.cartApi.asked.last, 'aleppo');
      expect(find.text('شحن إلى المحافظات'), findsOneWidget);
      expect(find.text('توصيل دمشق'), findsNothing);
      expect(find.text(Strings.checkoutCarrierPaid), findsOneWidget);
      expect(find.text(Strings.checkoutPaidToCarrier), findsWidgets);
    });

    testWidgets('choosing another address filters the methods by its governorate', (tester) async {
      final f = await AppFlow.launch(
        tester,
        addressList: [addr(1, isDefault: true, label: 'البيت'), addr(2, governorate: 'aleppo', label: 'العمل')],
      );
      await f.open(tester, Routes.checkout);
      expect(find.text('توصيل دمشق'), findsOneWidget);
      expect(find.text('شحن إلى المحافظات'), findsNothing);

      await tapText(tester, find.text('العمل'));
      expect(f.cartApi.asked.last, 'aleppo');
      expect(find.text('شحن إلى المحافظات'), findsOneWidget);
      expect(find.text('توصيل دمشق'), findsNothing);
      // The totals follow the selected quote.
      expect(money('100000.00', 'SYP'), findsWidgets);
    });

    testWidgets('without an address no method is offered and the order cannot be confirmed', (tester) async {
      final f = await AppFlow.launch(tester, addressList: []);
      await f.open(tester, Routes.checkout);
      expect(find.text(Strings.checkoutNoAddress), findsOneWidget);
      expect(find.text(Strings.checkoutDeliveryNeedsAddress), findsOneWidget);
      expect(tester.widget<FilledButton>(tapTarget(Strings.checkoutConfirm)).onPressed, isNull);
      expect(f.orders.placeCalls, 0);
    });

    testWidgets('a guest is sent to login, not to checkout', (tester) async {
      final f = await AppFlow.launch(tester, signedIn: false);
      await f.open(tester, Routes.checkout);
      expect(find.text(Strings.loginLead), findsOneWidget);
      expect(find.text(Strings.checkoutConfirm), findsNothing);
    });

    testWidgets('CART_HAS_ISSUES sends the customer back to the cart', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.placeScript.add(err('CART_HAS_ISSUES', 409));
      await f.open(tester, Routes.checkout);
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(find.text(Strings.checkoutConfirm), findsNothing);
      expect(find.text(Strings.cartSummary), findsOneWidget); // the cart screen
    });

    testWidgets('INSUFFICIENT_STOCK goes back to the cart and says how many are left', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.placeScript.add(err('INSUFFICIENT_STOCK', 409, details: {'available': 3}));
      await f.open(tester, Routes.checkout);
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(find.text(Strings.cartSummary), findsOneWidget);
      expect(find.text(Strings.toastLow(3)), findsOneWidget);
    });

    testWidgets('PRICE_CHANGED keeps the customer here with the new totals and a notice', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.placeScript.add(err('PRICE_CHANGED', 409));
      await f.open(tester, Routes.checkout);
      f.cartApi.build = (g) => Cart(
            lines: [cartLine()],
            canCheckout: true,
            subtotals: const [CurrencyAmount(currency: 'SYP', amount: '120000.00')],
            totals: const [CurrencyAmount(currency: 'SYP', amount: '120000.00')],
            deliveryQuotes: const [
              DeliveryQuote(
                code: 'damascus_courier',
                name: 'توصيل دمشق',
                currency: 'SYP',
                fee: '15000.00',
                totals: [CurrencyAmount(currency: 'SYP', amount: '135000.00')],
              ),
            ],
          );
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(find.text(Strings.checkoutPriceChanged), findsOneWidget);
      expect(money('135000.00', 'SYP'), findsWidgets);
      expect(find.text(Strings.successTitle), findsNothing);
      // Confirming again is a new attempt with new totals, so a new key.
      f.orders.placeScript.add(orderDetail());
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(f.orders.keys.length, 2);
      expect(f.orders.keys[0], isNot(f.orders.keys[1]));
      expect(f.orders.requests.last.expectedTotals, {'SYP': '135000.00'});
      expect(find.text(Strings.successTitle), findsWidgets);
    });

    testWidgets('DELIVERY_METHOD_NOT_AVAILABLE refreshes the methods with a notice', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.placeScript.add(err('DELIVERY_METHOD_NOT_AVAILABLE', 409));
      await f.open(tester, Routes.checkout);
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(find.text(Strings.checkoutMethodChanged), findsOneWidget);
      expect(tester.widget<FilledButton>(tapTarget(Strings.checkoutConfirm)).onPressed, isNull);
      // Choosing the method again makes the order possible.
      await tapText(tester, find.text('توصيل دمشق'));
      expect(tester.widget<FilledButton>(tapTarget(Strings.checkoutConfirm)).onPressed, isNotNull);
    });

    testWidgets('an unknown failure shows the backend message and keeps the form', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.placeScript.add(err('SOMETHING', 422, message: 'رسالة من الخادم'));
      await f.open(tester, Routes.checkout);
      await typeInto(tester, Strings.checkoutNotes, 'ملاحظتي');
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(find.text('رسالة من الخادم'), findsOneWidget);
      expect(find.text('ملاحظتي'), findsOneWidget);
    });

    testWidgets('a new address added right at checkout is selected and drives the methods', (tester) async {
      final f = await AppFlow.launch(tester, addressList: [addr(1, isDefault: true, label: 'البيت')]);
      await f.open(tester, Routes.checkout);
      await tapText(tester, find.widgetWithText(OutlinedButton, Strings.checkoutAddAddress));
      expect(find.text(Strings.addressesNewTitle), findsOneWidget);

      await tapText(tester, find.byType(DropdownButtonFormField<String>));
      await tapText(tester, find.text('حلب').last);
      await typeInto(tester, Strings.afLabel, 'المحل');
      await typeInto(tester, Strings.afDetails, 'شارع الفرقان، بناء 12، الطابق الأول');
      await tapText(tester, tapTarget(Strings.afSave));

      expect(f.addresses.drafts.single.governorate, 'aleppo');
      expect(f.addresses.drafts.single.latitude, ''); // the pin is optional
      // Back at checkout with the new address selected: province shipping.
      expect(find.text(Strings.checkoutTitle), findsWidgets);
      expect(f.cartApi.asked.last, 'aleppo');
      expect(find.text('شحن إلى المحافظات'), findsOneWidget);
      expect(find.text('المحل'), findsOneWidget);
    });
  });

  test('addresses used by the harness are typed', () {
    expect(addr(1), isA<Address>());
  });
  group('checkout: carrier-shipped recipient', () {
    Future<AppFlow> openProvince(WidgetTester tester) async {
      final f = await AppFlow.launch(tester, addressList: [addr(1, governorate: 'aleppo', isDefault: true)]);
      await f.open(tester, Routes.checkout);
      return f;
    }

    testWidgets('province shipping names the carrier and asks for the recipient; the phone starts as the account number', (tester) async {
      await openProvince(tester);
      expect(find.text(Strings.checkoutCarrierVia('القدموس')), findsOneWidget);
      expect(find.widgetWithText(TextField, Strings.checkoutRecipientName), findsOneWidget);
      final phone = tester.widget<TextField>(find.widgetWithText(TextField, Strings.checkoutRecipientPhone));
      expect(phone.controller!.text, '+963933123456');
      final name = tester.widget<TextField>(find.widgetWithText(TextField, Strings.checkoutRecipientName));
      expect(name.controller!.text, isEmpty); // never guessed
    });

    testWidgets('Damascus shows no recipient fields and no carrier sentence', (tester) async {
      final f = await AppFlow.launch(tester);
      await f.open(tester, Routes.checkout);
      expect(find.text(Strings.checkoutRecipientName), findsNothing);
      expect(find.textContaining('سيتم شحنها'), findsNothing);
    });

    testWidgets('a one-word name or an empty phone is refused on the device, nothing is sent', (tester) async {
      final f = await openProvince(tester);
      await typeInto(tester, Strings.checkoutRecipientName, 'محمد');
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(find.text(Strings.checkoutRecipientNameInvalid), findsOneWidget);
      await typeInto(tester, Strings.checkoutRecipientName, 'محمد أحمد خالد');
      await typeInto(tester, Strings.checkoutRecipientPhone, '');
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(find.text(Strings.checkoutRecipientPhoneRequired), findsOneWidget);
      expect(f.orders.placeCalls, 0);
    });

    testWidgets('the order request carries the cleaned name and the phone', (tester) async {
      final f = await openProvince(tester);
      f.orders.placeScript.add(orderDetail(recipient: const OrderRecipient(name: 'محمد أحمد خالد', phone: '+963944000111')));
      await typeInto(tester, Strings.checkoutRecipientName, '  محمد   أحمد خالد ');
      await typeInto(tester, Strings.checkoutRecipientPhone, '0944 000 111');
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      expect(f.orders.placeCalls, 1);
      final r = f.orders.requests.single;
      expect(r.deliveryMethodCode, 'province_shipping');
      expect(r.recipientName, 'محمد أحمد خالد');
      expect(r.recipientPhone, '0944 000 111');
      expect(r.toJson()['recipient_name'], 'محمد أحمد خالد');
    });

    testWidgets('an order without a recipient sends none', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.placeScript.add(orderDetail());
      await f.open(tester, Routes.checkout);
      await tapText(tester, tapTarget(Strings.checkoutConfirm));
      final json = f.orders.requests.single.toJson();
      expect(json.containsKey('recipient_name'), isFalse);
      expect(json.containsKey('recipient_phone'), isFalse);
    });

    testWidgets('the order screen shows the carrier and the recipient', (tester) async {
      final f = await AppFlow.launch(tester);
      f.orders.detailsById[7] = orderDetail(
        carrierName: 'القدموس',
        recipient: const OrderRecipient(name: 'محمد أحمد خالد', phone: '+963944000111'),
      );
      await f.open(tester, Routes.orderPath(7));
      expect(find.text('${Strings.orderCarrier}: القدموس'), findsOneWidget);
      expect(find.text('محمد أحمد خالد'), findsOneWidget);
      expect(find.text('+963944000111'), findsOneWidget);
    });
  });
}
