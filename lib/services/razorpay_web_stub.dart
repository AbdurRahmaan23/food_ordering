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
  return false;
}

