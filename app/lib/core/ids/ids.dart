import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Client-generated, time-sortable UUIDv7 identifiers.
String newId() => _uuid.v7();
