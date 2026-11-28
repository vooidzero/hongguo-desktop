import 'dart:convert';
import 'package:test/test.dart';
import 'package:hongguo_api/src/signing/legacy.dart';
import 'package:hongguo_api/src/signing/primitives.dart';

void main() {
  test('legacy Ladon matches both upstream golden vectors', () {
    expect(
      helios(1700000000, 0x04030201, license: '1611921764', aid: '1967'),
      'AQIDBKM7Y7bWnOIUXmTybD6/MpGbuge4sBwUJsyHVivhtMsH',
    );
    expect(
      helios(1800000000, 0x04030201, license: '1611921764'),
      'AQIDBPhgjvKhYEWp2lodHDSBnITF8APHUjBLe2ja98bNrRn+',
    );
  });
  test('Argus binds query, body, timestamp and nonce to upstream golden values', () {
    expect(
      argus(
        'aid=1967&device_id=test-device&iid=test-install',
        null,
        1700000000,
        659662259,
      ),
      '8oGwZRLe2V38m+1gfqIeLa2MoV9ZBWosW5Y0NXKHAB2aEYRF86eNA7rLWm6xUCiwYMBDI/yq5ajsCmDF+Zws9KOfZO0mqezSYjF9/D5C1EliRxXJBBuZBaQZJgT6gakwiRnJkm+8F1ZVFIFO9GxkdwLxdxYidY2sLQjAsG8q4241ayJ/0zOxsVJNlqzPs7PfJb83zY6J1eIUaugTB6QnbXOKEQUgLhiYC0Uszr1vBP2Vj1cgtWu0IgouGM/ie3CohEAkY2oOkN/W1leWheBszijv',
    );
    const query =
        'aid=8662&device_id=7000000000000000001&iid=7000000000000000002&version_name=7.1.3.32&_rticket=1800000000999&ts=1800000000';
    final body = utf8.encode(
      '{"video_id":"123","biz_param":{"video_platform":3}}',
    );
    expect(
      argus(query, body, 1800000000, 4294967295),
      '8oGzD48Lx0I+DCXDwk+l2r54SBRLSexXn2DlWQdGZE1UFZXj1GWup1ztpbF3eGeKcJAItaddhQwgYm7odM2byEYHtJ0pNvNUAoumWtQPqducerNIGe0Hs3z5V7oJDVgEySh6Kqc69jI8T+zU13SblzavSSZGSegC030jul66JPvjsBGzZoerKy88GDYDbumRNPCtqnfztLNNlGwmnA+0Tv+dnBC1xJ9rIEBThybfhq8wL5YqxxstLwuLGffOIlbxoQdheycfZBDpJG5kiK4eX7b3gr+PVkmCZBkJleZIYDl22UQS7nQGJKyu/a0U2MC7oWo=',
    );
  });
}
