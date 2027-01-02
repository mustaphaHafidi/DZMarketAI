import 'package:dzmarket/src/services/app_error_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppErrorService.isSkippableAppError', () {
    test('skips non-fatal errors when no authenticated user is present', () {
      final skipped = AppErrorService.isSkippableAppError(
        message: 'SocketException: Failed host lookup',
        context: 'listings.refresh',
        fatal: false,
        hasAuthenticatedUser: false,
      );

      expect(skipped, isTrue);
    });

    test('skips known realtime JWT noise for authenticated users', () {
      final skipped = AppErrorService.isSkippableAppError(
        message:
            'RealtimeSubscribeException(channelError, InvalidJWTToken, details: null)',
        context: 'chat_hub.watch_conversations',
        fatal: false,
        hasAuthenticatedUser: true,
      );

      expect(skipped, isTrue);
    });

    test('skips realtime timeout noise even when surfaced as fatal', () {
      final skipped = AppErrorService.isSkippableAppError(
        message:
            'RealtimeSubscribeException(status: RealtimeSubscribeStatus.timedOut, details: null)',
        context: 'chat_hub.watch_conversations',
        fatal: true,
        hasAuthenticatedUser: true,
      );

      expect(skipped, isTrue);
    });

    test('skips offline noise in known transient contexts', () {
      final skipped = AppErrorService.isSkippableAppError(
        message: 'SocketException: Failed host lookup api.dzmarket.pro',
        context: 'profile.load_locations',
        fatal: false,
        hasAuthenticatedUser: true,
      );

      expect(skipped, isTrue);
    });

    test('keeps actionable RLS errors', () {
      final skipped = AppErrorService.isSkippableAppError(
        message:
            'new row violates row-level security policy for table "profiles"',
        context: 'profile.save',
        fatal: false,
        hasAuthenticatedUser: true,
      );

      expect(skipped, isFalse);
    });

    test('skips non-actionable media decode noise', () {
      final skipped = AppErrorService.isSkippableAppError(
        message: 'EncodingError: The source image cannot be decoded.',
        context: 'my_listings.avatar',
        fatal: false,
        hasAuthenticatedUser: true,
      );

      expect(skipped, isTrue);
    });

    test('skips public storage 400 noise when UI falls back gracefully', () {
      final skipped = AppErrorService.isSkippableAppError(
        message:
            'HttpException: Invalid statusCode: 400, uri = https://api.dzmarket.pro/storage/v1/object/public/products/user/file.jpg',
        context: 'my_listings.avatar',
        fatal: false,
        hasAuthenticatedUser: true,
      );

      expect(skipped, isTrue);
    });

    test('keeps fatal errors even without authenticated user', () {
      final skipped = AppErrorService.isSkippableAppError(
        message: 'StateError: fatal bootstrap failure',
        context: 'main.bootstrap',
        fatal: true,
        hasAuthenticatedUser: false,
      );

      expect(skipped, isFalse);
    });

    test('a lost connection is not a crash, a real defect still is', () {
      const lost = <String>[
        'RealtimeSubscribeException(status: RealtimeSubscribeStatus.channelError, '
            'details: RealtimeCloseEvent(code: 1002, reason: ))',
        'RealtimeSubscribeException(status: RealtimeSubscribeStatus.channelError, '
            'details: Exception: "InvalidJWTToken: Token has expired 6349 seconds ago")',
        'RealtimeSubscribeException(status: RealtimeSubscribeStatus.timedOut, '
            'details: null)',
        "ClientException with SocketException: Failed host lookup: 'api.dzmarket.pro'",
      ];
      const defects = <String>[
        'Null check operator used on a null value',
        'RangeError (index): Invalid value: Valid value range is empty: 0',
        'PostgrestException(message: permission denied, code: 42501)',
      ];

      expect(lost.where(AppErrorService.isConnectionFailure), lost);
      expect(defects.where(AppErrorService.isConnectionFailure), isEmpty);
    });

    test('classifies transient API failures as non-fatal', () {
      const message =
          'ClientException with SocketException: Connection timed out '
          '(OS Error: Connection timed out, errno = 110)';

      expect(AppErrorService.isNetworkFailure(message), isTrue);
      expect(
        AppErrorService.shouldMarkFatal(message: message, requestedFatal: true),
        isFalse,
      );
    });
  });
}
