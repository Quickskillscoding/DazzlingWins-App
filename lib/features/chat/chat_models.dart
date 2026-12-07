import '../../core/api.dart';
import '../../core/format.dart';

/// The website chat thread this screen talks to. "help" is the site's Agents Chat
/// (help_center_* tables), the one admins and agents answer from the back office.
const String kLiveChatSection = 'help';

/// File name the website uses to recognise a voice note.
const String kVoiceNoteName = 'voice-note.m4a';

/// Longest text the server stores per message.
const int kMaxChatTextLength = 5000;

/// Longest voice note the app records.
const Duration kMaxVoiceNote = Duration(minutes: 3);

const Set<String> _imageTypes = {'image/jpeg', 'image/png', 'image/webp', 'image/gif'};

/// One message of the Live Chat thread (a row of the website's /api/chat/messages).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderRole,
    required this.body,
    this.senderName = '',
    this.createdAt,
    this.attachmentPath = '',
    this.attachmentName = '',
    this.attachmentType = '',
    this.attachmentUrl = '',
    this.replyTo = '',
    this.pending = false,
    this.localFile = '',
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: strOf(json['id']),
        senderRole: strOf(json['sender_role'], 'admin'),
        senderName: strOf(json['sender_display_name']),
        body: strOf(json['body']),
        createdAt: parseTime(json['created_at']),
        attachmentPath: strOf(json['attachment_path']),
        attachmentName: strOf(json['attachment_name']),
        attachmentType: strOf(json['attachment_type']),
        attachmentUrl: strOf(json['attachment_url']),
        replyTo: strOf(json['reply_to']),
      );

  final String id;

  /// "user" = the player, anything else = the DazzlingWins team.
  final String senderRole;
  final String senderName;
  final String body;
  final DateTime? createdAt;
  final String attachmentPath;
  final String attachmentName;
  final String attachmentType;

  /// Short-lived signed link to the private attachment.
  final String attachmentUrl;

  /// Id of the message this one answers.
  final String replyTo;

  /// Still being sent from this phone (not on the server yet).
  final bool pending;

  /// Local file of a [pending] attachment, shown until the upload finishes.
  final String localFile;

  bool get mine => senderRole == 'user';
  bool get hasAttachment => attachmentPath.isNotEmpty || localFile.isNotEmpty;

  String get _mime => attachmentType.split(';').first.trim().toLowerCase();

  bool get isVoice => hasAttachment && (_mime.startsWith('audio/') || attachmentName.startsWith('voice-note.'));
  bool get isImage => hasAttachment && !isVoice && _imageTypes.contains(_mime);

  /// Name shown above a team message.
  String get teamName => senderName.trim().isEmpty ? 'Support' : senderName.trim();

  /// One-line summary used in reply previews (same wording as the website).
  String get preview {
    if (body.isNotEmpty) return body;
    if (isVoice) return 'Voice message';
    if (isImage) return 'Photo';
    return attachmentName.isEmpty ? 'Attachment' : attachmentName;
  }

  ChatMessage withUrl(String url) => ChatMessage(
        id: id,
        senderRole: senderRole,
        senderName: senderName,
        body: body,
        createdAt: createdAt,
        attachmentPath: attachmentPath,
        attachmentName: attachmentName,
        attachmentType: attachmentType,
        attachmentUrl: url,
        replyTo: replyTo,
        pending: pending,
        localFile: localFile,
      );
}

/// "3:07 PM"
String chatClock(DateTime? t) {
  if (t == null) return '';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

const List<String> _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Today", "Yesterday" or "Oct 9" / "Oct 9, 2025".
String chatDayLabel(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final day = DateTime(t.year, t.month, t.day);
  final diff = DateTime(n.year, n.month, n.day).difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  final base = '${_monthNames[t.month - 1]} ${t.day}';
  return t.year == n.year ? base : '$base, ${t.year}';
}

bool sameChatDay(DateTime? a, DateTime? b) =>
    a != null && b != null && a.year == b.year && a.month == b.month && a.day == b.day;

/// "0:07", "2:15"
String chatDuration(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Promo codes in a message: 8 characters of A–Z, 2–9 and @#$%&* with at least one letter, digit
/// and symbol (the website's code format), or an older DW-XXXXXX code. Same rule as the website
/// chat's copy buttons (lib/chat-code-tokens.ts).
final RegExp _promoToken = RegExp(r'(?<![A-Za-z0-9@#$%&*-])(DW-[A-Z0-9]{6,}|[A-Z0-9@#$%&*]{8})(?![A-Za-z0-9@#$%&*])');

List<String> promoCodesIn(String body) {
  final out = <String>[];
  for (final m in _promoToken.allMatches(body)) {
    final code = m.group(1)!;
    final ok = code.startsWith('DW-') ||
        (RegExp(r'[A-Z]').hasMatch(code) && RegExp(r'[0-9]').hasMatch(code) && RegExp(r'[@#$%&*]').hasMatch(code));
    if (ok && !out.contains(code)) out.add(code);
  }
  return out;
}

/// Messages per request: the newest page when the chat opens or refreshes, then one page per
/// "load older" as the player scrolls up. A request never grows with the length of the chat.
const int kChatPageLimit = 100;

/// Oldest first, same order as the server (time, then id).
int compareChatMessages(ChatMessage a, ChatMessage b) {
  final ta = a.createdAt, tb = b.createdAt;
  if (ta != null && tb != null) {
    final byTime = ta.compareTo(tb);
    if (byTime != 0) return byTime;
  }
  return a.id.compareTo(b.id);
}

/// Applies a refresh of the NEWEST page. When older history exists ([hasMore]), the messages the
/// player already loaded by scrolling up (older than the page's first message) are kept.
List<ChatMessage> mergeNewestPage(List<ChatMessage> local, List<ChatMessage> page, bool hasMore) {
  if (!hasMore || page.isEmpty) return page;
  final start = page.first;
  final pageIds = {for (final m in page) m.id};
  final older = local.where((m) => !pageIds.contains(m.id) && compareChatMessages(m, start) < 0);
  return [...older, ...page];
}

/// Adds an older page in front of what is shown, without duplicates.
List<ChatMessage> prependOlderPage(List<ChatMessage> local, List<ChatMessage> older) {
  final known = {for (final m in local) m.id};
  final merged = [...older.where((m) => !known.contains(m.id)), ...local]..sort(compareChatMessages);
  return merged;
}
