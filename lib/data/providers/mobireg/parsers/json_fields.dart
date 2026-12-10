List<Map<String, dynamic>> objectsOf(Object? data, String view) {
  if (data is! List) {
    throw FormatException('View $view: expected a list', data.runtimeType);
  }
  return data.map((item) {
    if (item is! Map<String, dynamic>) {
      throw FormatException('View $view: expected objects', item.runtimeType);
    }
    return item;
  }).toList();
}

int intField(Map<String, dynamic> json, String key, String view) {
  final value = json[key];
  if (value is! int) {
    throw FormatException(
      'View $view: "$key" is not an int',
      json.keys.toList(),
    );
  }
  return value;
}

String stringField(Map<String, dynamic> json, String key, String view) {
  return _textOf(json[key]) ??
      (throw FormatException(
        'View $view: "$key" is not text',
        json.keys.toList(),
      ));
}

String? nullableStringField(
  Map<String, dynamic> json,
  String key,
  String view,
) {
  return json[key] == null ? null : stringField(json, key, view);
}

String? optionalStringField(Map<String, dynamic> json, String key) {
  final value = _textOf(json[key]);
  return value != null && value.isNotEmpty ? value : null;
}

String? _textOf(Object? value) {
  return switch (value) {
    final String text => text,
    final num number => '$number',
    _ => null,
  };
}
