import '../../core/api.dart';
import '../levels/x_rule.dart';

// Wording and input rules of the website's game-account windows (Create Account, Buy Score,
// Redeem Score, Transfer Score). The server enforces every rule; this file only mirrors what the
// player reads and catches obvious mistakes before a request is sent.

/// Manual account: 3–24 letters, numbers, dots, - or _ (lib/game-accounts.ts isValidManualUsername).
bool isValidGameUsername(String value) => RegExp(r'^[a-zA-Z0-9._-]{3,24}$').hasMatch(value);

/// Manual account: any non-empty password up to 64 characters (isValidManualPassword).
bool isValidGamePassword(String value) {
  final v = value.trim();
  return v.isNotEmpty && v.length <= 64;
}

const String kUsernameRule = 'Username must be 3–24 letters, numbers, dots, - or _.';

/// Share of a bonus-play redeem paid to the Current Wallet at a level (same as the website's
/// bonusPlayRedeemRateForLevel): Level 0 10%, Level 1 20%, Level 2 25%, Level 3 30%, Level 4 35%,
/// then 5% more per level, never above 100%.
double bonusPlayRateForLevel(int level) {
  if (level <= 0) return 0.10;
  final rate = 0.15 + 0.05 * level;
  return rate > 1 ? 1 : (rate * 100).round() / 100;
}

String percentOf(double rate) => '${(rate * 100).round()}%';

/// Every level's share, as the website says it.
const String kBonusPlayShares = '10% at Level 0, 20% at Level 1, 25% at Level 2, 30% at Level 3, 35% at Level 4, and 5% more each level after';

/// The note under the wallet choice (the website's Buy Score wording). With [level], the
/// player's own share is named first.
({String title, String text}) walletNote(String wallet, {int? level}) => wallet == 'reward'
    ? (
        title: 'Reward Wallet score:',
        text: 'Your Dazzling Deals rewards. When you redeem a game played with it, the Reward Wallet cash share of your winnings goes to your Current Wallet.',
      )
    : wallet == 'bonus'
    ? (
        title: 'Bonus Wallet score:',
        text: level == null
            ? 'You get a share of your winnings in your Current Wallet when you redeem: $kBonusPlayShares. The rest goes to your XP.'
            : 'At your level (Level $level) you get ${percentOf(bonusPlayRateForLevel(level))} of your winnings in your Current Wallet when you redeem; the rest goes to your XP. Shares: $kBonusPlayShares.',
      )
    : (title: 'Current Wallet score:', text: 'You can claim your winnings according to your XP level. Level up to claim more when you redeem.');

String walletName(String wallet) => wallet == 'bonus' ? 'Bonus Wallet' : wallet == 'reward' ? 'Reward Wallet' : 'Current Wallet';

String _whole(double v) => v.isFinite ? v.toStringAsFixed(0) : '0';

/// The line under "Redeem Score". [info] is the answer of GET /api/game-accounts/redeem;
/// [starterCap] is the cash cap of the player's level (Bronze 100, Silver 150); [level] the
/// player's XP level.
///
/// info['bonusPlay'] comes from the server: true only when the LAST add-score on this game came
/// from the Bonus Wallet. Earlier adds never matter. info['lastAdd'] is that add, shown to the player.
String redeemHint(Map<String, dynamic> info, double starterCap, {int level = 0}) {
  final rule = _redeemRuleHint(info, starterCap, level);
  final last = lastAddLine(info);
  return last == null ? rule : '$last\n$rule';
}

/// "Last score added to this game from: Current Wallet (\$10.00)", or null when none is on record.
String? lastAddLine(Map<String, dynamic> info) {
  final add = info['lastAdd'];
  if (add is! Map) return null;
  final wallet = add['wallet'];
  if (wallet != 'bonus' && wallet != 'current' && wallet != 'reward') return null;
  final name = walletName(wallet as String);
  final amount = double.tryParse('${add['amount']}') ?? 0;
  return 'Last score added to this game from: $name${amount > 0 ? ' (\$${amount.toStringAsFixed(2)})' : ''}';
}

String _redeemRuleHint(Map<String, dynamic> info, double starterCap, int level) {
  final last = info['lastAdd'];
  if (last is Map && last['wallet'] == 'reward') {
    return 'Your last score on this game was added from the Reward Wallet. When the redeem is approved, the Reward Wallet cash share goes to your Current Wallet; the rest is kept as the fee.';
  }
  if (info['bonusPlay'] == true) {
    return 'Your last score on this game was added from the Bonus Wallet. You receive ${percentOf(bonusPlayRateForLevel(level))} '
        'of a redeem in your Current Wallet at Level $level; the rest goes to your XP.';
  }
  // X Rule players: 3x–(5 + level)x of the last deposit instead of the XP caps.
  final xRule = XRuleStatus.from(info['xRule']);
  if (xRule != null) return xRule.redeemHint;
  if (info['starter'] == true) {
    final cap = _whole(starterCap);
    return 'No redeem limit. At your level you receive 80% of a redeem up to $cap, or $cap for anything above that. The rest goes to your XP.';
  }
  return 'Level cap ${_whole(numOf(info['dailyCap']))} / day · ${_whole(numOf(info['dailyRemaining']))} left today. Paid in full up to your daily cap; anything above it converts to XP.';
}

/// The line under "Transfer Score". [info] is the answer of GET /api/game-accounts/transfer.
String transferHint(Map<String, dynamic> info) =>
    'Level cap ${_whole(numOf(info['dailyCap']))} / day · ${_whole(numOf(info['dailyRemaining']))} left today. Max 100 per request. Extra score converts to XP.';

const String kNoTransferTarget = 'Create an account on another game first. Only games with a ready account appear here.';

/// Why a score cannot be bought from [wallet] right now, or null when the balance covers it.
String? balanceProblem({required String wallet, required double amount, required double currentWallet, required double bonusWallet, double rewardWallet = 0}) {
  final balance = wallet == 'bonus' ? bonusWallet : wallet == 'reward' ? rewardWallet : currentWallet;
  if (amount <= balance + 0.000001) return null;
  if (wallet == 'reward') return 'Your Reward Wallet does not have enough balance for this score.';
  return wallet == 'bonus'
      ? 'Your Bonus Wallet does not have enough balance for this score.'
      : 'Your Current Wallet does not have enough balance. Deposit first, then try again.';
}

/// Lines shown one after another on the wait screens (same as the website).
const List<String> kCreateLines = [
  'Creating your game account…',
  'Adding score to your vault…',
  'Locking in username & password…',
  'Almost there — stay on this page…',
];
const List<String> kBuyLines = ['Sending your add-score request…', 'Waiting for admin to add score…', 'Almost there — stay on this page…'];
const List<String> kRedeemLines = ['Redeeming your game score…', 'Moving score into your wallet…', 'Almost there — stay on this page…'];
const List<String> kTransferLines = ['Moving score to your other game…', 'Balancing both game vaults…', 'Almost there — stay on this page…'];

/// "done" for an approved request, "rejected" for a declined one, "pending" otherwise.
String requestOutcome(Object? status) {
  final s = strOf(status).toLowerCase();
  if (s == 'ready' || s == 'approved' || s == 'done') return 'done';
  if (s == 'rejected' || s == 'declined' || s == 'cancelled') return 'rejected';
  return 'pending';
}
