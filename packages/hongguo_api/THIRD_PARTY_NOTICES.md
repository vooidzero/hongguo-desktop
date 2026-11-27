# Protocol reference

This package is an independent Dart implementation. It does not import, link,
execute, or require the openhongguo SDK at runtime.

Protocol constants, registration-envelope specification, field mappings and
the explicitly named test fixtures are derived from:

- Project: openhongguo
- Author: beilunyang and contributors
- Source: https://github.com/beilunyang/openhongguo
- Revision: cac5dbc0e1150c0f93e309d8de68bb483f50f499 (v0.4.1)
- License: Apache License 2.0, reproduced in licenses/openhongguo.txt

The Dart implementation, models, error handling, transport and test harness
are new code. Adapted protocol descriptions and copied fixtures retain the
upstream attribution. Test fixtures contain synthetic media.invalid URLs and
are never used as application data.
