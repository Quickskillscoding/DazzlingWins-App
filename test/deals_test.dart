import 'package:dazzlingwins/features/deals/deals_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Public settings exactly as GET /api/dazzling-deals sends them.
Map<String, dynamic> settingsJson({bool weekly = true, bool loyalty = true, bool daybreak = true, bool fullmoon = true}) => {
      'weekly': weekly ? {'title': 'Exclusive Weekly Reward', 'description': 'd', 'cta': 'Deposit Now', 'percent': 10} : null,
      'loyalty': loyalty ? {'title': 'Loyalty Bonus', 'description': 'd', 'cta': 'Claim Bonus', 'base': 50, 'step': 25} : null,
      'daybreak': daybreak ? {'title': 'Daybreak Payback', 'description': 'd', 'cta': 'Claim Payback', 'percent': 5, 'min': 5} : null,
      'fullmoon': fullmoon ? {'title': 'Full Moon Payout', 'description': 'd', 'cta': 'Claim Payout', 'percent': 5, 'min': 50} : null,
      'banner': 'All Rewards are 50% Redeemable',
    };

DealsStatus status({Map<String, dynamic> extra = const {}, Map<String, Map<String, dynamic>> offers = const {}}) => DealsStatus.fromJson({
      'weekDeposits': 0,
      'todayDeposits': 0,
      'monthDeposits': 0,
      'level': 0,
      'claimed': <String, dynamic>{},
      ...extra,
      'offers': {for (final k in kDealKinds) k: offers[k] ?? <String, dynamic>{'claimable': false}},
    })!;

DealCard cardOf(List<DealCard> cards, String kind) => cards.firstWhere((c) => c.kind == kind);

void main() {
  final settings = DealsSettings.fromJson(settingsJson());

  group('card builder (same as the website)', () {
    test('four cards in order with tags; paused offers are left out', () {
      final cards = buildDealCards(settings, null);
      expect(cards.map((c) => c.kind), ['weekly', 'loyalty', 'daybreak', 'fullmoon']);
      expect(cards.map((c) => c.tag), ['Weekly', 'Loyalty', 'Daily', 'Monthly']);
      final some = DealsSettings.fromJson(settingsJson(loyalty: false));
      expect(buildDealCards(some, null).map((c) => c.kind), ['weekly', 'daybreak', 'fullmoon']);
      final none = DealsSettings.fromJson(settingsJson(weekly: false, loyalty: false, daybreak: false, fullmoon: false));
      expect(buildDealCards(none, null), isEmpty);
      expect(dealBanner(none, const []), isNull);
    });

    test('visitors: sign up, percent and minimums', () {
      final cards = buildDealCards(settings, null);
      expect(cards.every((c) => c.signUp && c.buttonText == null), isTrue);
      expect(cardOf(cards, 'weekly').amountText, '10%');
      expect(cardOf(cards, 'weekly').caption, '10% cashback on any deposit');
      expect(cardOf(cards, 'daybreak').amountText, '\$5');
      expect(cardOf(cards, 'daybreak').footer, 'Minimum payback claim: \$5.');
      expect(cardOf(cards, 'fullmoon').amountText, '\$50');
    });

    test('signed in, nothing claimable: earned so far, rounded down', () {
      final cards = buildDealCards(settings, status(extra: {'weekDeposits': 123.45, 'todayDeposits': 99.99, 'monthDeposits': 333.33, 'level': 1}, offers: {'loyalty': {'claimable': false, 'level': 2}}));
      expect(cardOf(cards, 'weekly').amountText, '\$12.34');
      expect(cardOf(cards, 'daybreak').amountText, '\$4.99');
      expect(cardOf(cards, 'fullmoon').amountText, '\$16.66');
      expect(cardOf(cards, 'loyalty').caption, 'Your Level 2 bonus');
      expect(cardOf(cards, 'loyalty').footer, 'Your current loyalty status: Level 1.');
    });

    test('claimable: ready with "<button> \$amount"', () {
      final cards = buildDealCards(settings, status(offers: {
        'weekly': {'claimable': true, 'amount': 42.5},
        'loyalty': {'claimable': true, 'amount': 75, 'level': 2},
        'daybreak': {'claimable': true, 'amount': 6},
        'fullmoon': {'claimable': true, 'amount': 51.66},
      }));
      expect(cards.every((c) => c.ready), isTrue);
      expect(cardOf(cards, 'weekly').buttonText, 'Deposit Now \$42.50');
      expect(cardOf(cards, 'loyalty').caption, 'Your Level 2 bonus is ready');
      expect(cardOf(cards, 'daybreak').buttonText, 'Claim Payback \$6');
      expect(cardOf(cards, 'fullmoon').caption, "Last month's payout is ready");
    });

    test('claimed and locked notes', () {
      final cards = buildDealCards(settings, status(extra: {
        'level': 3,
        'loyaltyLock': true,
        'loyaltyClaimableLevel': 2,
        'claimed': {'weeklyLastWeek': true, 'daybreakToday': true, 'fullmoonLastMonth': true},
      }));
      expect(cardOf(cards, 'weekly').doneNote, "Last week's cashback claimed");
      expect(cardOf(cards, 'loyalty').doneNote, 'Claimed today');
      expect(cardOf(cards, 'loyalty').buttonText, isNull);
      expect(cardOf(cards, 'daybreak').doneNote, 'Claimed today');
      expect(cardOf(cards, 'fullmoon').doneNote, "Last month's payout claimed");
    });

    test('banner under the cards', () {
      expect(dealBanner(settings, buildDealCards(settings, null)), 'All Rewards are 50% Redeemable');
    });
  });

  group('reminders', () {
    const r1 = DealReminder(kind: 'daybreak', title: 'Daybreak Payback', amount: 5, reason: 'r', key: 'daybreak:2026-11-16');

    test('announces each key once and notes a level rise; never the first level', () {
      final first = planReminders(null, [r1], 2);
      expect(first.show, hasLength(1));
      expect(first.levelUp, isNull);
      final again = planReminders(first.next, [r1], 2);
      expect(again.show, isEmpty);
      expect(planReminders(first.next, [r1], 3).levelUp, 3);
    });

    test('keeps the newest 50 keys', () {
      final many = [for (var i = 0; i < 60; i++) DealReminder(kind: 'daybreak', title: 'D', amount: 1, reason: 'r', key: 'k$i')];
      final plan = planReminders(null, many, 0);
      expect(plan.next.keys, hasLength(50));
      expect(plan.next.keys.last, 'k59');
    });
  });

  test('money and percent format like the website', () {
    expect(dealMoney(1000), '\$1,000');
    expect(dealMoney(12.5), '\$12.50');
    expect(dealPercent(7.5), '7.5%');
    expect(floorCents(4.9995), 4.99);
  });
}
