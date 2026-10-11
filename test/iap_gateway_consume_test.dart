// Passerelle réelle : les consommables ne sont JAMAIS consommés par le plugin
// avant la réponse du serveur (autoConsume: false), puis consommés
// explicitement via InAppPurchaseAndroidPlatformAddition.consumePurchase.
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'package:auryel/data/iap_gateway.dart';

class _SpyAddition implements InAppPurchaseAndroidPlatformAddition {
  final List<String> consumed = <String>[];
  List<GooglePlayPurchaseDetails> past = <GooglePlayPurchaseDetails>[];

  @override
  Future<BillingResultWrapper> consumePurchase(PurchaseDetails purchase) async {
    consumed.add(purchase.verificationData.serverVerificationData);
    return const BillingResultWrapper(responseCode: BillingResponse.ok);
  }

  @override
  Future<QueryPurchaseDetailsResponse> queryPastPurchases({
    String? applicationUserName,
  }) async => QueryPurchaseDetailsResponse(pastPurchases: past);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyIap implements InAppPurchase {
  _SpyIap(this.addition);
  final _SpyAddition addition;
  bool? lastAutoConsume;
  final List<PurchaseDetails> completed = <PurchaseDetails>[];

  @override
  Future<bool> buyConsumable({
    required PurchaseParam purchaseParam,
    bool autoConsume = true,
  }) async {
    lastAutoConsume = autoConsume;
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase);
  }

  // getPlatformAddition<T>() : intercepté ici (type générique du plugin).
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #getPlatformAddition
      ? addition
      : super.noSuchMethod(invocation);
}

GooglePlayPurchaseDetails _google(
  String productId,
  String token, {
  PurchaseStateWrapper state = PurchaseStateWrapper.purchased,
}) => GooglePlayPurchaseDetails.fromPurchase(
  PurchaseWrapper(
    orderId: 'o-$token',
    packageName: 'com.auryel.auryel',
    purchaseTime: 1,
    purchaseToken: token,
    signature: 's',
    products: <String>[productId],
    isAutoRenewing: false,
    originalJson: '{}',
    isAcknowledged: false,
    purchaseState: state,
  ),
).single;

ProductDetails _product(String id) => ProductDetails(
  id: id,
  title: id,
  description: id,
  price: '1 €',
  rawPrice: 1,
  currencyCode: 'EUR',
);

void main() {
  test('buyConsumable : autoConsume false (pas de consommation avant '
      'le serveur)', () async {
    final iap = _SpyIap(_SpyAddition());
    await InAppPurchaseGateway(iap: iap).buyConsumable(_product('x'));
    expect(iap.lastAutoConsume, isFalse);
  });

  test('consumePurchase Android -> consumePurchase du plugin, '
      'pas completePurchase', () async {
    final addition = _SpyAddition();
    final iap = _SpyIap(addition);
    await InAppPurchaseGateway(iap: iap)
        .consumePurchase(_google('auryel_extra_hour', 'tok-1'));
    expect(addition.consumed, ['tok-1']);
    expect(iap.completed, isEmpty);
  });

  test(
    'consumePurchase hors Android -> completePurchase si en attente',
    () async {
      final iap = _SpyIap(_SpyAddition());
      final pd = PurchaseDetails(
        purchaseID: 't1',
        productID: 'auryel_extra_hour',
        verificationData: PurchaseVerificationData(
          localVerificationData: 'l',
          serverVerificationData: 's',
          source: 'app_store',
        ),
        transactionDate: '1',
        status: PurchaseStatus.purchased,
      )..pendingCompletePurchase = true;
      await InAppPurchaseGateway(iap: iap).consumePurchase(pd);
      expect(iap.completed, [pd]);
    },
  );

  test('queryUnconsumedPurchases Android -> achats non consommés', () async {
    final addition = _SpyAddition()
      ..past = [_google('auryel_pack_3h', 'tok-2')];
    final gateway = InAppPurchaseGateway(iap: _SpyIap(addition));
    final list = await gateway.queryUnconsumedPurchases();
    expect(list.single.productID, 'auryel_pack_3h');
  });
}
