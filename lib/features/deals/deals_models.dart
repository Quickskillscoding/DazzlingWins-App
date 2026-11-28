import '../../core/api.dart';

/// Dazzling Deals, exactly as the website serves them (GET /api/dazzling-deals): four offers,
/// all paid into the Reward Wallet. Every rule is enforced by the database; the app only draws
/// what the server answers. buildDealCards is the same pure builder as the website's
/// (lib/dazzling-deals.ts), so the site and the app always agree.

const List<String> kDealKinds = ['weekly', 'loyalty', 'daybreak', 'fullmoon'];

/// One enabled offer from the public settings (a paused offer is null on the server).
class DealOffer {
  const DealOffer({
    required this.kind,
    required this.title,
    required this.description,
    required this.cta,
    this.percent,
    this.min,
    this.base,
    this.step,
  });

  static DealOffer? fromJson(String kind, Object? raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    double? n(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    final title = strOf(j['title']).trim();
    if (title.isEmpty) return null;
    return DealOffer(
      kind: kind,
      title: title,
      description: strOf(j['description']).trim(),
      cta: strOf(j['cta'], 'Claim').trim(),
      percent: n(j['percent']),
      min: n(j['min']),
      base: n(j['base']),
      step: n(j['step']),
    );
  }

  final String kind;
  final String title;
  final String description;
  final String cta;
  final double? percent;
  final double? min;
  final double? base;
  final double? step;

  String get signature => '$kind|$title|$description|$cta|$percent|$min|$base|$step';
}

class DealsSettings {
  const DealsSettings({this.weekly, this.loyalty, this.daybreak, this.fullmoon, this.banner = ''});

  factory DealsSettings.fromJson(Map<String, dynamic> j) => DealsSettings(
        weekly: DealOffer.fromJson('weekly', j['weekly']),
        loyalty: DealOffer.fromJson('loyalty', j['loyalty']),
        daybreak: DealOffer.fromJson('daybreak', j['daybreak']),
        fullmoon: DealOffer.fromJson('fullmoon', j['fullmoon']),
        banner: strOf(j['banner']).trim(),
      );

  final DealOffer? weekly;
  final DealOffer? loyalty;
  final DealOffer? daybreak;
  final DealOffer? fullmoon;
  final String banner;

  DealOffer? offer(String kind) => switch (kind) {
        'weekly' => weekly,
        'loyalty' => loyalty,
        'daybreak' => daybreak,
        'fullmoon' => fullmoon,
        _ => null,
      };

  String get signature => '${weekly?.signature}|${loyalty?.signature}|${daybreak?.signature}|${fullmoon?.signature}|$banner';
}

/// What the database says about one offer for this player right now.
class DealEval {
  const DealEval({required this.kind, this.claimable = false, this.amount = 0, this.key = '', this.reason, this.level});

  factory DealEval.fromJson(String kind, Object? raw) {
    final j = raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
    return DealEval(
      kind: kind,
      claimable: j['claimable'] == true,
      amount: numOf(j['amount']),
      key: strOf(j['key']),
      reason: j['reason'] is String ? j['reason'] as String : null,
      level: j['level'] is num ? (j['level'] as num).toInt() : null,
    );
  }

  final String kind;
  final bool claimable;
  final double amount;
  final String key;
  final String? reason;
  final int? level;

  String get signature => '$kind|$claimable|$amount|$key|$level';
}

/// The signed-in player's status (the website's dazzling_deals_status()).
class DealsStatus {
  const DealsStatus({
    this.weekDeposits = 0,
    this.todayDeposits = 0,
    this.monthDeposits = 0,
    this.level = 0,
    this.loyaltyClaimableLevel,
    this.loyaltyLock = false,
    this.weeklyClaimedLastWeek = false,
    this.daybreakClaimedToday = false,
    this.fullmoonClaimedLastMonth = false,
    this.offers = const {},
    this.rewardWallet = 0,
  });

  static DealsStatus? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    final claimed = j['claimed'] is Map ? Map<String, dynamic>.from(j['claimed'] as Map) : const <String, dynamic>{};
    final offers = j['offers'] is Map ? Map<String, dynamic>.from(j['offers'] as Map) : const <String, dynamic>{};
    return DealsStatus(
      weekDeposits: numOf(j['weekDeposits']),
      todayDeposits: numOf(j['todayDeposits']),
      monthDeposits: numOf(j['monthDeposits']),
      level: numOf(j['level']).toInt(),
      loyaltyClaimableLevel: j['loyaltyClaimableLevel'] is num ? (j['loyaltyClaimableLevel'] as num).toInt() : null,
      loyaltyLock: j['loyaltyLock'] == true,
      weeklyClaimedLastWeek: claimed['weeklyLastWeek'] == true,
      daybreakClaimedToday: claimed['daybreakToday'] == true,
      fullmoonClaimedLastMonth: claimed['fullmoonLastMonth'] == true,
      offers: {for (final k in kDealKinds) k: DealEval.fromJson(k, offers[k])},
      rewardWallet: numOf(j['rewardWallet']),
    );
  }

  final double weekDeposits;
  final double todayDeposits;
  final double monthDeposits;
  final int level;
  final int? loyaltyClaimableLevel;
  final bool loyaltyLock;
  final bool weeklyClaimedLastWeek;
  final bool daybreakClaimedToday;
  final bool fullmoonClaimedLastMonth;
  final Map<String, DealEval> offers;
  final double rewardWallet;

  DealEval eval(String kind) => offers[kind] ?? DealEval(kind: kind);

  String get signature =>
      '$weekDeposits|$todayDeposits|$monthDeposits|$level|$loyaltyClaimableLevel|$loyaltyLock|$weeklyClaimedLastWeek|'
      '$daybreakClaimedToday|$fullmoonClaimedLastMonth|$rewardWallet|${kDealKinds.map((k) => eval(k).signature).join(',')}';
}

/// One answer of GET /api/dazzling-deals.
class DealsData {
  const DealsData({required this.settings, required this.ready, required this.signedIn, required this.status});

  factory DealsData.fromJson(Map<String, dynamic> j) => DealsData(
        settings: DealsSettings.fromJson(mapOf(j['settings'])),
        ready: j['ready'] == true,
        signedIn: j['signedIn'] == true,
        status: DealsStatus.fromJson(j['status']),
      );

  final DealsSettings settings;
  final bool ready;
  final bool signedIn;
  final DealsStatus? status;

  String get signature => '$ready|$signedIn|${settings.signature}|${status?.signature}';
}

// ─── Money ────────────────────────────────────────────────────────────────────

double floorCents(double v) => ((v * 1e6).round() / 1e4).floorToDouble() / 100;

/// "$1,000" / "$12.50": whole dollars without cents, like the website's deal cards.
String dealMoney(double value) {
  final v = value.isFinite ? value : 0.0;
  final cents = (v.abs() * 100).round();
  final whole = (cents ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  final rest = cents % 100;
  final tail = rest == 0 ? '' : '.${rest.toString().padLeft(2, '0')}';
  return '${v < 0 ? '-' : ''}\$$buf$tail';
}

/// "10%" / "7.5%"
String dealPercent(double value) {
  final rounded = (value * 100).round() / 100;
  final text = rounded == rounded.roundToDouble() ? rounded.toStringAsFixed(0) : rounded.toString();
  return '$text%';
}

double loyaltyGift(int level, DealOffer offer) {
  if (level < 1) return 0;
  return floorCents((offer.base ?? 0) + (offer.step ?? 0) * (level - 1));
}

// ─── Card builder ─────────────────────────────────────────────────────────────

const String kDealEmptyText = 'New deals are on their way. Check back soon.';
const String kDealClaimedText = 'Claimed! It is in your Reward Wallet.';
const String kDealSignUpText = 'Sign up to take part';

class DealCard {
  const DealCard({
    required this.kind,
    required this.tag,
    required this.title,
    required this.amountText,
    required this.caption,
    required this.footer,
    this.ready = false,
    this.buttonText,
    this.doneNote,
    this.signUp = false,
  });

  final String kind;
  final String tag;
  final String title;
  final String amountText;
  final String caption;
  final String footer;
  final bool ready;
  final String? buttonText;
  final String? doneNote;
  final bool signUp;
}

const Map<String, String> _tags = {'weekly': 'Weekly', 'loyalty': 'Loyalty', 'daybreak': 'Daily', 'fullmoon': 'Monthly'};

/// All cards, in page order, for the enabled offers. [status] is null for visitors.
List<DealCard> buildDealCards(DealsSettings settings, DealsStatus? status) {
  final cards = <DealCard>[];
  final visitor = status == null;

  DealCard card(DealOffer o, {required String amountText, required String caption, required String footer, double? claimAmount, String? doneNote}) =>
      DealCard(
        kind: o.kind,
        tag: _tags[o.kind]!,
        title: o.title,
        amountText: amountText,
        caption: caption,
        footer: footer,
        ready: claimAmount != null,
        buttonText: claimAmount != null ? '${o.cta} ${dealMoney(claimAmount)}' : null,
        doneNote: doneNote,
        signUp: visitor,
      );

  final weekly = settings.weekly;
  if (weekly != null) {
    final pct = weekly.percent ?? 0;
    const footer = 'Claim at the end of each week (Monday, UTC).';
    if (visitor) {
      cards.add(card(weekly, amountText: dealPercent(pct), caption: '${dealPercent(pct)} cashback on any deposit', footer: footer));
    } else if (status.eval('weekly').claimable) {
      final a = status.eval('weekly').amount;
      cards.add(card(weekly, amountText: dealMoney(a), caption: "Last week's cashback is ready", footer: footer, claimAmount: a));
    } else {
      cards.add(card(weekly,
          amountText: dealMoney(floorCents(status.weekDeposits * pct / 100)),
          caption: 'Your cashback this week',
          footer: footer,
          doneNote: status.weeklyClaimedLastWeek ? "Last week's cashback claimed" : null));
    }
  }

  final loyalty = settings.loyalty;
  if (loyalty != null) {
    if (visitor) {
      cards.add(card(loyalty, amountText: dealMoney(loyaltyGift(1, loyalty)), caption: 'Your Level 1 bonus', footer: 'Level up with deposits to unlock a bigger gift.'));
    } else {
      final e = status.eval('loyalty');
      final footer = 'Your current loyalty status: Level ${status.level}.';
      if (e.claimable && e.level != null) {
        cards.add(card(loyalty, amountText: dealMoney(e.amount), caption: 'Your Level ${e.level} bonus is ready', footer: footer, claimAmount: e.amount));
      } else {
        final level = status.loyaltyLock && status.loyaltyClaimableLevel != null ? status.loyaltyClaimableLevel! : (e.level ?? status.level + 1);
        cards.add(card(loyalty,
            amountText: dealMoney(loyaltyGift(level, loyalty)),
            caption: 'Your Level $level bonus',
            footer: footer,
            doneNote: status.loyaltyLock ? 'Claimed today' : null));
      }
    }
  }

  final daybreak = settings.daybreak;
  if (daybreak != null) {
    final pct = daybreak.percent ?? 0;
    final min = daybreak.min ?? 0;
    final footer = 'Minimum payback claim: ${dealMoney(min)}.';
    if (visitor) {
      cards.add(card(daybreak, amountText: dealMoney(min), caption: '${dealPercent(pct)} of every deposit today', footer: footer));
    } else if (status.eval('daybreak').claimable) {
      final a = status.eval('daybreak').amount;
      cards.add(card(daybreak, amountText: dealMoney(a), caption: 'Your daybreak payback is ready', footer: footer, claimAmount: a));
    } else {
      cards.add(card(daybreak,
          amountText: dealMoney(floorCents(status.todayDeposits * pct / 100)),
          caption: 'Your daybreak payback earned',
          footer: footer,
          doneNote: status.daybreakClaimedToday ? 'Claimed today' : null));
    }
  }

  final fullmoon = settings.fullmoon;
  if (fullmoon != null) {
    final pct = fullmoon.percent ?? 0;
    final min = fullmoon.min ?? 0;
    const footer = 'Claim on the 1st of each month (UTC).';
    if (visitor) {
      cards.add(card(fullmoon, amountText: dealMoney(min), caption: "${dealPercent(pct)} of a month's deposits", footer: footer));
    } else if (status.eval('fullmoon').claimable) {
      final a = status.eval('fullmoon').amount;
      cards.add(card(fullmoon, amountText: dealMoney(a), caption: "Last month's payout is ready", footer: footer, claimAmount: a));
    } else {
      cards.add(card(fullmoon,
          amountText: dealMoney(floorCents(status.monthDeposits * pct / 100)),
          caption: 'Your full moon payout earned',
          footer: footer,
          doneNote: status.fullmoonClaimedLastMonth ? "Last month's payout claimed" : null));
    }
  }

  return cards;
}

/// The banner under the cards, only when at least one card shows.
String? dealBanner(DealsSettings settings, List<DealCard> cards) => cards.isNotEmpty && settings.banner.isNotEmpty ? settings.banner : null;

// ─── Reminders ────────────────────────────────────────────────────────────────

class DealReminder {
  const DealReminder({required this.kind, required this.title, required this.amount, required this.reason, required this.key});

  factory DealReminder.fromJson(Map<String, dynamic> j) => DealReminder(
        kind: strOf(j['kind']),
        title: strOf(j['title']),
        amount: numOf(j['amount']),
        reason: strOf(j['reason']),
        key: strOf(j['key']),
      );

  final String kind;
  final String title;
  final double amount;
  final String reason;
  final String key;
}

const int kReminderMemoryLimit = 50;

class ReminderMemory {
  const ReminderMemory({required this.keys, required this.level});
  final List<String> keys;
  final int? level;
}

class ReminderPlan {
  const ReminderPlan({required this.show, required this.levelUp, required this.next});
  final List<DealReminder> show;
  final int? levelUp;
  final ReminderMemory next;
}

/// Same as the website: announce each key once; note a level rise; the first time a player
/// is seen only the level is remembered, never announced.
ReminderPlan planReminders(ReminderMemory? memory, List<DealReminder> reminders, int level) {
  final known = {...?memory?.keys};
  final show = reminders.where((r) => !known.contains(r.key)).toList();
  final levelUp = memory != null && memory.level != null && level > memory.level! ? level : null;
  final shownKeys = show.map((r) => r.key).toSet();
  final keys = [...?memory?.keys.where((k) => !shownKeys.contains(k)), ...show.map((r) => r.key)];
  final trimmed = keys.length > kReminderMemoryLimit ? keys.sublist(keys.length - kReminderMemoryLimit) : keys;
  return ReminderPlan(show: show, levelUp: levelUp, next: ReminderMemory(keys: trimmed, level: level));
}
