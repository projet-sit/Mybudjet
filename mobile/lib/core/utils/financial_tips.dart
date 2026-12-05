import '../../models/dashboard.dart';
import 'money.dart';

/// Conseil affichable dans les statistiques.
///
/// Les conseils sont calculés UNIQUEMENT à partir des données réelles de
/// l'utilisateur (aucune estimation inventée) et formulés sans culpabiliser.
class FinancialTip {
  const FinancialTip({
    required this.title,
    required this.message,
    required this.tone,
  });

  final String title;
  final String message;

  /// 'positive' | 'warning' | 'info'
  final String tone;
}

/// Construit au maximum [maxTips] conseils à partir des chiffres réels.
/// Renvoie une liste vide quand il n'y a pas assez de données : mieux vaut
/// aucun conseil qu'un conseil inventé.
List<FinancialTip> buildFinancialTips({
  required StatsData stats,
  required int savingsAmount,
  int maxTips = 3,
}) {
  final tips = <FinancialTip>[];
  final hasData = stats.periodExpenses > 0 || stats.periodIncomes > 0;

  if (stats.previousPeriodExpenses > 0) {
    final change = stats.expenseChange;
    if (change <= -10) {
      tips.add(
        FinancialTip(
          title: 'Tes dépenses diminuent',
          message:
              'Tu as dépensé ${change.abs()} % de moins que sur la période '
              'précédente. Continue sur cette lancée.',
          tone: 'positive',
        ),
      );
    } else if (change >= 20) {
      tips.add(
        FinancialTip(
          title: 'Dépenses en hausse',
          message:
              'Tes dépenses ont augmenté de $change % par rapport à la période '
              'précédente. Regarde la catégorie la plus élevée ci-dessous pour '
              'voir d’où vient la différence.',
          tone: 'warning',
        ),
      );
    }
  }

  if (stats.byCategory.isNotEmpty) {
    final top = stats.byCategory.first;
    if (top.percent >= 40) {
      tips.add(
        FinancialTip(
          title: 'Catégorie principale : ${top.category}',
          message:
              '${top.percent} % de tes dépenses de la période concernent '
              '« ${top.category} ». C’est le premier poste à surveiller si tu '
              'veux réduire sans te priver ailleurs.',
          tone: 'info',
        ),
      );
    }
  }

  if (stats.periodIncomes > 0 && stats.periodBalance < 0) {
    tips.add(
      FinancialTip(
        title: 'Dépenses supérieures aux revenus',
        message:
            'Sur cette période, tes dépenses dépassent tes revenus de '
            '${formatMoneyCurrent(stats.periodBalance.abs())}. Ce n’est pas un '
            'échec : c’est un signal pour ajuster les prochaines dépenses.',
        tone: 'warning',
      ),
    );
  } else if (stats.periodBalance > 0) {
    tips.add(
      FinancialTip(
        title: 'Solde positif sur la période',
        message:
            'Il te reste ${formatMoneyCurrent(stats.periodBalance)} après tes '
            'dépenses. Tu peux les affecter à un objectif d’épargne.',
        tone: 'positive',
      ),
    );
  }

  if (savingsAmount > 0) {
    tips.add(
      FinancialTip(
        title: 'Épargne en place',
        message:
            'Tu as ${formatMoneyCurrent(savingsAmount)} mis de côté. Cette '
            'réserve reste sur ton compte et n’est pas comptée comme dépense.',
        tone: 'positive',
      ),
    );
  }

  if (!hasData) {
    return const [];
  }
  return tips.take(maxTips).toList();
}
