class NotificationModel {
  final String title;
  final String message;
  final String time;
  final String routeName;
  final bool isRead;

  NotificationModel.fromJson(Map<String, dynamic> json)
    : title = _readPayload(json, 'title', fallback: 'Notification'),
      message = _readPayload(
        json,
        'message',
        fallback: 'You have a new update.',
      ),
      time = _readTime(json),
      routeName = _readPayload(json, 'route_name'),
      isRead = json['read_at'] != null;

  static Map<String, dynamic> _payload(Map<String, dynamic> json) {
    final data = json['data'];
    return data is Map ? Map<String, dynamic>.from(data) : json;
  }

  static String _readPayload(
    Map<String, dynamic> json,
    String key, {
    String fallback = '',
  }) {
    final value = _payload(json)[key] ?? json[key];
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static String _readTime(Map<String, dynamic> json) {
    final raw =
        _payload(json)['created_at'] ??
        json['created_at'] ??
        json['updated_at'] ??
        json['time'];
    if (raw == null) return '';
    final parsed = DateTime.tryParse(raw.toString())?.toLocal();
    if (parsed == null) return raw.toString();
    return '${parsed.day.toString().padLeft(2, '0')}/'
        '${parsed.month.toString().padLeft(2, '0')}/'
        '${parsed.year} ${_formatClock(parsed)}';
  }

  static String _formatClock(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final suffix = value.hour >= 12 ? 'PM' : 'AM';
    return '${hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')} $suffix';
  }
}
