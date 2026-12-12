/// Small helpers for the backend's direct and resource-wrapped JSON shapes.
///
/// The API reference documents direct resources, while some deployments wrap
/// responses in `{ data: ... }` or a resource-specific key. Keeping that
/// tolerance here prevents every feature service from duplicating casts.
class ApiResponse {
  ApiResponse._();

  static Map<String, dynamic>? asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, value) => MapEntry(key.toString(), value));
    }
    return null;
  }

  static Map<String, dynamic>? resourceMap(
    dynamic value, {
    List<String> keys = const [],
  }) {
    final map = asMap(value);
    if (map == null) return null;

    for (final key in keys) {
      final nested = asMap(map[key]);
      if (nested != null) return nested;
    }

    final data = asMap(map['data']);
    if (data != null) {
      for (final key in keys) {
        final nested = asMap(data[key]);
        if (nested != null) return nested;
      }
      return data;
    }
    return map;
  }

  static List<dynamic> resourceList(
    dynamic value, {
    List<String> keys = const [],
  }) {
    if (value is List) return value;
    final map = asMap(value);
    if (map == null) return const [];

    for (final key in keys) {
      final list = map[key];
      if (list is List) return list;
    }
    final data = map['data'];
    if (data is List) return data;
    final dataMap = asMap(data);
    if (dataMap != null) {
      for (final key in keys) {
        final nested = dataMap[key];
        if (nested is List) return nested;
      }
    }
    return const [];
  }

  static String? message(dynamic value) {
    final map = asMap(value);
    final message = map?['message'] ?? map?['error'];
    if (message is String && message.trim().isNotEmpty) return message;
    if (message is List && message.isNotEmpty) return message.first.toString();
    return null;
  }
}
