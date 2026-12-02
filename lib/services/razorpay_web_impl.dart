import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

Future<void> _ensureRazorpayScriptLoaded() async {
  if (globalContext.has('Razorpay')) return;

  final completer = Completer<void>();
  final doc = globalContext['document'] as JSObject;
  final head = doc['head'] as JSObject;
  final script =
      doc.callMethod<JSObject>('createElement'.toJS, 'script'.toJS);

  script['src'] = 'https://checkout.razorpay.com/v1/checkout.js'.toJS;
  script['async'] = true.toJS;
  script['onload'] = (() {
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  script['onerror'] = ((JSAny? _) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('Could not load Razorpay Checkout script.'),
      );
    }
  }).toJS;

  head.callMethod<JSAny?>('appendChild'.toJS, script);
  await completer.future.timeout(const Duration(seconds: 10));
}

Future<bool> openRazorpayWebCheckout({
  required String razorpayKeyId,
  required int amountInPaise,
  required String razorpayOrderId,
  required String description,
  required String customerName,
  required String customerEmail,
  required String mobile,
  required void Function(String paymentId, String signature) onSuccess,
  required void Function(String reason) onFailure,
}) async {
  try {
    await _ensureRazorpayScriptLoaded();
    if (!globalContext.has('Razorpay')) {
      return false;
    }

    var settled = false;
    final rzpCtor = globalContext['Razorpay'] as JSFunction;
    final options = <String, Object?>{
      'key': razorpayKeyId,
      'amount': amountInPaise,
      'currency': 'INR',
      'name': 'FreshBites',
      'description': description,
      'order_id': razorpayOrderId,
      'prefill': {
        'name': customerName,
        'email': customerEmail,
        'contact': mobile,
      },
      'theme': {
        'color': '#E65100',
      },
      'handler': ((JSObject response) {
        if (settled) return;
        settled = true;
        final paymentId =
            (response['razorpay_payment_id'] as JSString?)?.toDart ?? '';
        final signature =
            (response['razorpay_signature'] as JSString?)?.toDart ?? '';
        onSuccess(paymentId, signature);
      }).toJS,
      'modal': {
        'ondismiss': (() {
          if (settled) return;
          settled = true;
          onFailure('Payment cancelled by user.');
        }).toJS,
      },
    }.jsify() as JSObject;

    final instance = rzpCtor.callAsConstructor<JSObject>(options);
    instance.callMethod<JSAny?>(
      'on'.toJS,
      'payment.failed'.toJS,
      ((JSObject errResponse) {
        if (settled) return;
        settled = true;
        final err = errResponse['error'] as JSObject?;
        final desc = (err?['description'] as JSString?)?.toDart ??
            'Razorpay payment failed.';
        onFailure(desc);
      }).toJS,
    );
    instance.callMethod<JSAny?>('open'.toJS);
    return true;
  } catch (_) {
    return false;
  }
}

