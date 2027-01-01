import 'package:dzmarket/src/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Columns of `public.profiles` in production (2027-01-01). The API refuses a
/// whole row that names any other column.
const _columns = {
  'id',
  'email',
  'full_name',
  'avatar_url',
  'role',
  'created_at',
  'phone',
  'wilaya',
  'bio',
  'is_public',
  'daira',
  'location_lat',
  'location_lng',
  'is_seller',
  'status',
};

void main() {
  const user = User(
    id: 'u1',
    appMetadata: {},
    userMetadata: {'full_name': 'Amina', 'phone': '0550000000', 'lang': 'ar'},
    aud: 'authenticated',
    email: 'a@example.com',
    createdAt: '2027-01-01T00:00:00Z',
  );

  test('a new profile row only names columns that exist', () {
    final row = AuthService.newProfileRow(user);
    expect(row.keys.toSet().difference(_columns), isEmpty);
  });

  test('a new profile row is a public buyer with the sign-up details', () {
    expect(AuthService.newProfileRow(user), {
      'id': 'u1',
      'email': 'a@example.com',
      'full_name': 'Amina',
      'phone': '0550000000',
      'is_public': true,
      'role': 'buyer',
      'is_seller': false,
    });
  });
}
