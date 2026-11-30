# Protocol reference

This package is an independent Dart implementation. It does not import, link,
execute, or require the openhongguo SDK at runtime.

Protocol constants, registration-envelope specification, signature algorithms,
signature lookup tables, golden vectors, field mappings and
the explicitly named test fixtures are derived from:

- Project: openhongguo
- Author: beilunyang and contributors
- Source: https://github.com/beilunyang/openhongguo
- Revision: cac5dbc0e1150c0f93e309d8de68bb483f50f499 (v0.4.1)
- License: Apache License 2.0, reproduced in licenses/openhongguo.txt

The Dart implementation, models, error handling, transport and test harness
are new code. Adapted protocol descriptions and copied fixtures retain the
upstream attribution. Signature algorithm ports live in lib/src/signing;
headers_v5.tsv, medusa_v5.tsv and f13_v5.txt retain upstream test vectors.
Response fixtures contain synthetic media.invalid URLs. Fixtures are never
used as application data.

The spade envelope algorithm in lib/src/media.dart and the public reference
vector in test/media_test.dart are adapted from upstream internal/drm/spade.go
and spade_test.go at the revision above. Synthetic test vectors are generated
locally and cross-checked against that Go implementation.
