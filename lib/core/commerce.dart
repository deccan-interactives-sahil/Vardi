import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'catalog.dart';
import 'platform.dart';

class VardiApi {
  VardiApi([String location = const String.fromEnvironment('VARDI_API_ORIGIN')])
    : origin = Uri.tryParse(location);
  final Uri? origin;
  bool get configured =>
      origin?.scheme == 'https' &&
      origin?.host.isNotEmpty == true &&
      origin?.userInfo.isEmpty == true;
  Future<Json> get(String path) => request('GET', path);
  Future<Json> post(String path, Json data) =>
      request('POST', path, input: data);
  Future<Json> request(String method, String path, {Json? input}) async {
    final base = origin;
    if (!configured || base == null)
      throw StateError('Service is not configured');
    final url = base.resolve(path);
    if (url.origin != base.origin || url.userInfo.isNotEmpty) {
      throw const FormatException('Unexpected service origin');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.openUrl(method, url);
      request.followRedirects = false;
      request.headers.add(HttpHeaders.acceptHeader, 'application/json');
      if (input != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(input));
      }
      final res = await request.close().timeout(const Duration(seconds: 14));
      if (res.statusCode < 200 || res.statusCode >= 300)
        throw HttpException('Service status ${res.statusCode}');
      final bytes = <int>[];
      await for (final part in res.timeout(const Duration(seconds: 12))) {
        if (bytes.length + part.length > 2 * 1024 * 1024)
          throw const FormatException('Service response too large');
        bytes.addAll(part);
      }
      return object(jsonDecode(utf8.decode(bytes)));
    } finally {
      client.close(force: true);
    }
  }
}

class VardiBilling extends ChangeNotifier {
  VardiBilling(this.api, this.device);
  final VardiApi api;
  final Device device;
  static const all = 'vardi_all_access_99', legacy = 'vardi_pro_lifetime';
  static String force(String id) => 'vardi_force_$id';
  final owned = <String, DateTime>{};
  final receiptHashes = <String, String>{};
  final products = <String, ProductDetails>{};
  StreamSubscription<List<PurchaseDetails>>? events;
  bool loading = false, available = false, purchasing = false;
  bool get canPurchase => available && !loading && !purchasing;
  String? status;
  final processing = <String>{};
  Future<void> pendingGrants = Future.value();
  bool hasPass(String id) {
    final cutoff = DateTime.now().subtract(const Duration(days: 14));
    return [
      all,
      legacy,
      force(id),
    ].any((sku) => owned[sku]?.isAfter(cutoff) == true);
  }

  Future<void> load() async {
    try {
      final stored = await Device.channel.invokeMethod<String>('secureGrants');
      if (stored == null) return;
      final grants = object(jsonDecode(stored));
      for (final item in grants.entries) {
        if (time(item.value) case final at?) owned[item.key] = at;
      }
      for (final entry in object(grants['_receipts']).entries) {
        if (owned.containsKey(entry.key) && entry.value is String) {
          receiptHashes[entry.key] = entry.value as String;
        }
      }
    } on PlatformException {
      /* Access can be restored through Play and the verifier. */
    } on MissingPluginException {
      /* Widgets and offline preview have no native store. */
    } catch (_) {
      /* An invalid cache grants nothing. */
    }
  }

  Future<void> start(Set<String> trackSkus) async {
    if (!api.configured || loading) return;
    loading = true;
    available = false;
    status = null;
    notifyListeners();
    try {
      if (!await _verificationConfigured()) return;
      final store = InAppPurchase.instance;
      events ??= store.purchaseStream.listen(
        (items) async {
          for (final event in items) {
            await update(event);
          }
        },
        onError: (Object _) {
          status = 'Play Billing could not be reached';
          notifyListeners();
        },
      );
      available = await store.isAvailable();
      if (!available) {
        status = 'Google Play purchases are unavailable on this device';
        return;
      }
      final answer = await store.queryProductDetails({all, ...trackSkus});
      for (final p in answer.productDetails) {
        products[p.id] = p;
      }
      if (answer.error != null) status = 'Play Billing could not be reached';
    } catch (_) {
      status = 'Play Billing could not be reached';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> buy(String sku) async {
    final product = products[sku];
    if (!canPurchase || product == null || !api.configured) return;
    purchasing = true;
    notifyListeners();
    try {
      if (!await _verificationConfigured()) return;
      final started = await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started) {
        status = 'The purchase could not start';
        notifyListeners();
      }
    } catch (_) {
      status = 'The purchase could not start';
    } finally {
      purchasing = false;
      notifyListeners();
    }
  }

  Future<bool> _verificationConfigured() async {
    try {
      final caps = await api.get('/v1/capabilities');
      if (caps['version'] == 1 && caps['playVerification'] == true) return true;
    } catch (_) {
      // A checkout requires a reachable deployment with receipt verification.
    }
    status = 'Purchase verification is currently unavailable.';
    return false;
  }

  Future<void> restore() async {
    if (!available || !api.configured) return;
    try {
      await InAppPurchase.instance.restorePurchases();
      status = 'Google Play restore requested';
    } catch (_) {
      status = 'Play Billing could not be reached';
    }
    notifyListeners();
  }

  Future<void> update(PurchaseDetails event) async {
    if (event.status == PurchaseStatus.pending) {
      status = 'Purchase pending';
      notifyListeners();
      return;
    }
    if (event.status == PurchaseStatus.canceled ||
        event.status == PurchaseStatus.error) {
      status = event.status == PurchaseStatus.canceled
          ? 'Purchase cancelled'
          : 'The purchase could not be completed';
      notifyListeners();
      return;
    }
    final sku = event.productID;
    final token = event.verificationData.serverVerificationData;
    final tokenHash = sha256.convert(utf8.encode(token)).toString();
    final operation = '$sku/$tokenHash';
    if (!processing.add(operation)) return;
    try {
      final verified = await api.post('/v1/verify-play', {
        'product': sku,
        'purchaseToken': token,
      });
      if (verified['product'] != sku || verified['purchased'] is! bool)
        throw const FormatException('Wrong product');
      final save = pendingGrants.then((_) async {
        final grants = {...owned}, hashes = {...receiptHashes};
        if (verified['purchased'] == true) {
          grants[sku] = DateTime.now().toUtc();
          hashes[sku] = tokenHash;
        } else if (hashes[sku] == tokenHash) {
          grants.remove(sku);
          hashes.remove(sku);
        } else {
          // An invalid or unrelated receipt cannot revoke a prior verified grant.
          return;
        }
        await Device.channel.invokeMethod<void>(
          'setSecureGrants',
          jsonEncode({
            ...grants.map((sku, date) => MapEntry(sku, date.toIso8601String())),
            '_receipts': hashes,
          }),
        );
        owned
          ..clear()
          ..addAll(grants);
        receiptHashes
          ..clear()
          ..addAll(hashes);
      });
      // A failed native write must not interrupt persistence of other purchases.
      pendingGrants = save.then((_) {}, onError: (Object _) {});
      await save;
      if (verified['purchased'] == true) {
        status = 'Your pass is active';
      } else {
        status = 'Google Play did not verify this purchase';
      }
      if (verified['purchased'] == true && event.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(event);
      }
    } catch (_) {
      status =
          'Could not verify the purchase. Try Restore Purchases when online.';
    } finally {
      processing.remove(operation);
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(events?.cancel());
    super.dispose();
  }
}
