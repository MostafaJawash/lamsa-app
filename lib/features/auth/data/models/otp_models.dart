/// `202` answer of the OTP request endpoints (`OtpChallengeOut`).
final class OtpChallenge {
  const OtpChallenge({
    required this.challengeId,
    required this.expiresIn,
    required this.resendAfter,
  });

  factory OtpChallenge.fromJson(Map<String, dynamic> json) => OtpChallenge(
    challengeId: json['challenge_id']! as String,
    expiresIn: (json['expires_in']! as num).toInt(),
    resendAfter: (json['resend_after']! as num).toInt(),
  );

  final String challengeId;

  /// Seconds until the code expires.
  final int expiresIn;

  /// Seconds before another code can be requested for the same phone.
  final int resendAfter;
}

/// `200` answer of `/auth/phone-otp/verify` (`OtpVerifiedOut`).
final class OtpVerified {
  const OtpVerified({required this.token, required this.expiresIn});

  factory OtpVerified.fromJson(Map<String, dynamic> json) => OtpVerified(
    token: json['verification_token']! as String,
    expiresIn: (json['expires_in']! as num).toInt(),
  );

  /// Sent as `phone_verification_token` to register / google complete /
  /// phone change. Bound to the phone, single use.
  final String token;
  final int expiresIn;
}

/// `GET /auth/phone-otp/status`: `available == false` means the WhatsApp
/// channel is down and registration is paused.
final class OtpStatus {
  const OtpStatus({required this.available, this.message});

  factory OtpStatus.fromJson(Map<String, dynamic> json) => OtpStatus(
    available: json['available'] != false,
    message: json['message'] as String?,
  );

  final bool available;
  final String? message;
}
