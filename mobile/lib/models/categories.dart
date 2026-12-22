import 'package:flutter/material.dart';

/// Catégories autorisées par le backend (aucune donnée fictive).
abstract final class ExpenseCategories {
  static const list = [
    ('Alimentation', Icons.restaurant_rounded),
    ('Transport', Icons.directions_car_rounded),
    ('Logement', Icons.home_rounded),
    ('Santé', Icons.favorite_rounded),
    ('Études', Icons.school_rounded),
    ('Communication', Icons.chat_bubble_rounded),
    ('Loisirs', Icons.sports_esports_rounded),
    ('Shopping', Icons.shopping_bag_rounded),
    ('Abonnements', Icons.subscriptions_rounded),
    ('Famille', Icons.family_restroom_rounded),
    ('Autres', Icons.more_horiz_rounded),
  ];

  static const paymentMethods = ['Espèces', 'Mobile Money', 'Carte', 'Virement'];
}

abstract final class IncomeCategories {
  static const list = ['Salaire', 'Business', 'Cadeau', 'Bourse', 'Autres'];
}
