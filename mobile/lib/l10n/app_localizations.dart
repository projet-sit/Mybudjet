import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// No description provided for @profile.
  ///
  /// In fr, this message translates to:
  /// **'Profil'**
  String get profile;

  /// No description provided for @preferences.
  ///
  /// In fr, this message translates to:
  /// **'Preferences'**
  String get preferences;

  /// No description provided for @appearance.
  ///
  /// In fr, this message translates to:
  /// **'Apparence'**
  String get appearance;

  /// No description provided for @lightTheme.
  ///
  /// In fr, this message translates to:
  /// **'Clair'**
  String get lightTheme;

  /// No description provided for @darkTheme.
  ///
  /// In fr, this message translates to:
  /// **'Sombre'**
  String get darkTheme;

  /// No description provided for @systemTheme.
  ///
  /// In fr, this message translates to:
  /// **'System'**
  String get systemTheme;

  /// No description provided for @language.
  ///
  /// In fr, this message translates to:
  /// **'Langue'**
  String get language;

  /// No description provided for @french.
  ///
  /// In fr, this message translates to:
  /// **'Francais'**
  String get french;

  /// No description provided for @english.
  ///
  /// In fr, this message translates to:
  /// **'Anglais'**
  String get english;

  /// No description provided for @currency.
  ///
  /// In fr, this message translates to:
  /// **'Devises'**
  String get currency;

  /// No description provided for @changeCurrency.
  ///
  /// In fr, this message translates to:
  /// **'Changer de devise'**
  String get changeCurrency;

  /// No description provided for @currencyConversionNotice.
  ///
  /// In fr, this message translates to:
  /// **'Les montants seront convertis dans la devise choisie'**
  String get currencyConversionNotice;

  /// No description provided for @cancel.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get cancel;

  /// No description provided for @change.
  ///
  /// In fr, this message translates to:
  /// **'Changer'**
  String get change;

  /// No description provided for @income.
  ///
  /// In fr, this message translates to:
  /// **'Revenus'**
  String get income;

  /// No description provided for @expenses.
  ///
  /// In fr, this message translates to:
  /// **'Depenses'**
  String get expenses;

  /// No description provided for @remaining.
  ///
  /// In fr, this message translates to:
  /// **'Reste'**
  String get remaining;

  /// No description provided for @monthBudget.
  ///
  /// In fr, this message translates to:
  /// **'Budget du mois'**
  String get monthBudget;

  /// No description provided for @privacyPolicy.
  ///
  /// In fr, this message translates to:
  /// **'Politique de confidentialite'**
  String get privacyPolicy;

  /// No description provided for @success.
  ///
  /// In fr, this message translates to:
  /// **'Operation enregistree'**
  String get success;

  /// No description provided for @savePending.
  ///
  /// In fr, this message translates to:
  /// **'En attente de synchronisation'**
  String get savePending;

  /// No description provided for @currencyXof.
  ///
  /// In fr, this message translates to:
  /// **'Franc CFA BCEAO (XOF)'**
  String get currencyXof;

  /// No description provided for @currencyXaf.
  ///
  /// In fr, this message translates to:
  /// **'Franc CFA BEAC (XAF)'**
  String get currencyXaf;

  /// No description provided for @currencyUsd.
  ///
  /// In fr, this message translates to:
  /// **'Dollar americain (USD)'**
  String get currencyUsd;

  /// No description provided for @currencyEur.
  ///
  /// In fr, this message translates to:
  /// **'Euro (EUR)'**
  String get currencyEur;

  /// No description provided for @currencyGbp.
  ///
  /// In fr, this message translates to:
  /// **'Livre sterling (GBP)'**
  String get currencyGbp;

  /// No description provided for @currencyNgn.
  ///
  /// In fr, this message translates to:
  /// **'Naira nigeria (NGN)'**
  String get currencyNgn;

  /// No description provided for @currencyGhs.
  ///
  /// In fr, this message translates to:
  /// **'Cedi ghanen (GHS)'**
  String get currencyGhs;

  /// No description provided for @currencyMad.
  ///
  /// In fr, this message translates to:
  /// **'Dirham marocain (MAD)'**
  String get currencyMad;

  /// No description provided for @currencyCad.
  ///
  /// In fr, this message translates to:
  /// **'Dollar canadien (CAD)'**
  String get currencyCad;

  /// No description provided for @homeTab.
  ///
  /// In fr, this message translates to:
  /// **'Accueil'**
  String get homeTab;

  /// No description provided for @transactionsTab.
  ///
  /// In fr, this message translates to:
  /// **'Operations'**
  String get transactionsTab;

  /// No description provided for @budgetsTab.
  ///
  /// In fr, this message translates to:
  /// **'Budgets'**
  String get budgetsTab;

  /// No description provided for @accountCreated.
  ///
  /// In fr, this message translates to:
  /// **'Compte cree avec succes'**
  String get accountCreated;

  /// No description provided for @loginSuccess.
  ///
  /// In fr, this message translates to:
  /// **'Connexion realisee'**
  String get loginSuccess;

  /// No description provided for @informationsConnexion.
  ///
  /// In fr, this message translates to:
  /// **'Informations de connexion'**
  String get informationsConnexion;

  /// No description provided for @informationsDuCompte.
  ///
  /// In fr, this message translates to:
  /// **'Informations du compte'**
  String get informationsDuCompte;

  /// No description provided for @informationsAdministratives.
  ///
  /// In fr, this message translates to:
  /// **'Informations administratives'**
  String get informationsAdministratives;

  /// No description provided for @preferencesFinancieres.
  ///
  /// In fr, this message translates to:
  /// **'Preferences financieres'**
  String get preferencesFinancieres;

  /// No description provided for @preferencesFinancieresEntreprise.
  ///
  /// In fr, this message translates to:
  /// **'Preferences financieres entreprise'**
  String get preferencesFinancieresEntreprise;

  /// No description provided for @profilEntreprise.
  ///
  /// In fr, this message translates to:
  /// **'Profil entreprise'**
  String get profilEntreprise;

  /// No description provided for @parametresTaxes.
  ///
  /// In fr, this message translates to:
  /// **'Parametres de taxes'**
  String get parametresTaxes;

  /// No description provided for @parametresFacturation.
  ///
  /// In fr, this message translates to:
  /// **'Parametres de facturation'**
  String get parametresFacturation;

  /// No description provided for @nouvelleCategorie.
  ///
  /// In fr, this message translates to:
  /// **'Nouvelle categorie'**
  String get nouvelleCategorie;

  /// No description provided for @colonnes.
  ///
  /// In fr, this message translates to:
  /// **'Colonnes'**
  String get colonnes;

  /// No description provided for @colonnesTitle.
  ///
  /// In fr, this message translates to:
  /// **'Colonnes'**
  String get colonnesTitle;

  /// No description provided for @colonnesSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Colonnes'**
  String get colonnesSubtitle;

  /// No description provided for @colonnesOperationCount.
  ///
  /// In fr, this message translates to:
  /// **'operations'**
  String get colonnesOperationCount;

  /// No description provided for @gestionDesPortefeuilles.
  ///
  /// In fr, this message translates to:
  /// **'Gestion des portefeuilles'**
  String get gestionDesPortefeuilles;

  /// No description provided for @creerPremierPortefeuille.
  ///
  /// In fr, this message translates to:
  /// **'Creer votre premier portefeuille'**
  String get creerPremierPortefeuille;

  /// No description provided for @tapPourConfigurer.
  ///
  /// In fr, this message translates to:
  /// **'Tapotez pour configurer'**
  String get tapPourConfigurer;

  /// No description provided for @actions.
  ///
  /// In fr, this message translates to:
  /// **'Actions'**
  String get actions;

  /// No description provided for @reseauPreferences.
  ///
  /// In fr, this message translates to:
  /// **'Notifications'**
  String get reseauPreferences;

  /// No description provided for @reseauAlertesBudget.
  ///
  /// In fr, this message translates to:
  /// **'Alertes de budget'**
  String get reseauAlertesBudget;

  /// No description provided for @reseauRappelsDepenses.
  ///
  /// In fr, this message translates to:
  /// **'Rappels de depenses'**
  String get reseauRappelsDepenses;

  /// No description provided for @reseauRappelsRevenus.
  ///
  /// In fr, this message translates to:
  /// **'Rappels de revenus recurrent'**
  String get reseauRappelsRevenus;

  /// No description provided for @reseauResumeHebdomadaire.
  ///
  /// In fr, this message translates to:
  /// **'Resume financier hebdomadaire'**
  String get reseauResumeHebdomadaire;

  /// No description provided for @reseauBilanMensuel.
  ///
  /// In fr, this message translates to:
  /// **'Bilan mensuel'**
  String get reseauBilanMensuel;

  /// No description provided for @facturation.
  ///
  /// In fr, this message translates to:
  /// **'Facturation'**
  String get facturation;

  /// No description provided for @logoSurFactures.
  ///
  /// In fr, this message translates to:
  /// **'Logo sur factures'**
  String get logoSurFactures;

  /// No description provided for @conditionsPaiement.
  ///
  /// In fr, this message translates to:
  /// **'Conditions de paiement'**
  String get conditionsPaiement;

  /// No description provided for @mentionsLegales.
  ///
  /// In fr, this message translates to:
  /// **'Mentions legales'**
  String get mentionsLegales;

  /// No description provided for @collaborateurs.
  ///
  /// In fr, this message translates to:
  /// **'Collaborateurs'**
  String get collaborateurs;

  /// No description provided for @abonnement.
  ///
  /// In fr, this message translates to:
  /// **'Abonnement'**
  String get abonnement;

  /// No description provided for @nomCommercial.
  ///
  /// In fr, this message translates to:
  /// **'Nom commercial'**
  String get nomCommercial;

  /// No description provided for @raisonSociale.
  ///
  /// In fr, this message translates to:
  /// **'Raison sociale'**
  String get raisonSociale;

  /// No description provided for @secteurActivite.
  ///
  /// In fr, this message translates to:
  /// **'Secteur d activite'**
  String get secteurActivite;

  /// No description provided for @description.
  ///
  /// In fr, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @identifiantFiscal.
  ///
  /// In fr, this message translates to:
  /// **'Identifiant fiscal'**
  String get identifiantFiscal;

  /// No description provided for @ifu.
  ///
  /// In fr, this message translates to:
  /// **'IFU'**
  String get ifu;

  /// No description provided for @rccm.
  ///
  /// In fr, this message translates to:
  /// **'RCCM'**
  String get rccm;

  /// No description provided for @informationsFacturation.
  ///
  /// In fr, this message translates to:
  /// **'Informations de facturation'**
  String get informationsFacturation;

  /// No description provided for @devisePrincipale.
  ///
  /// In fr, this message translates to:
  /// **'Devise principale'**
  String get devisePrincipale;

  /// No description provided for @tauxTvaParDefaut.
  ///
  /// In fr, this message translates to:
  /// **'Taux de TVA par defaut'**
  String get tauxTvaParDefaut;

  /// No description provided for @preixeNumerotation.
  ///
  /// In fr, this message translates to:
  /// **'Prefixe de num rotation'**
  String get preixeNumerotation;

  /// No description provided for @delaiPaiementParDefaut.
  ///
  /// In fr, this message translates to:
  /// **'Delai de paiement par defaut'**
  String get delaiPaiementParDefaut;

  /// No description provided for @nouvelleEntreprise.
  ///
  /// In fr, this message translates to:
  /// **'Nouvelle entreprise'**
  String get nouvelleEntreprise;

  /// No description provided for @entrepriseSettings.
  ///
  /// In fr, this message translates to:
  /// **'Parametres entreprise'**
  String get entrepriseSettings;

  /// No description provided for @personalSettings.
  ///
  /// In fr, this message translates to:
  /// **'Parametres personnels'**
  String get personalSettings;

  /// No description provided for @accountSettings.
  ///
  /// In fr, this message translates to:
  /// **'Parametres du compte'**
  String get accountSettings;

  /// No description provided for @parametresGeneraux.
  ///
  /// In fr, this message translates to:
  /// **'Parametres generaux'**
  String get parametresGeneraux;

  /// No description provided for @passerEspace.
  ///
  /// In fr, this message translates to:
  /// **'Passer d\'un espace a l\'autre'**
  String get passerEspace;

  /// No description provided for @changerMotDePasse.
  ///
  /// In fr, this message translates to:
  /// **'Changer le mot de passe'**
  String get changerMotDePasse;

  /// No description provided for @verificationEmail.
  ///
  /// In fr, this message translates to:
  /// **'Verification de l email'**
  String get verificationEmail;

  /// No description provided for @telephone.
  ///
  /// In fr, this message translates to:
  /// **'Telephone'**
  String get telephone;

  /// No description provided for @masquerSoldes.
  ///
  /// In fr, this message translates to:
  /// **'Masquer les soldes'**
  String get masquerSoldes;

  /// No description provided for @deverrouillageBiometrique.
  ///
  /// In fr, this message translates to:
  /// **'Deverrouillage biométrique'**
  String get deverrouillageBiometrique;

  /// No description provided for @sessions.
  ///
  /// In fr, this message translates to:
  /// **'Sessions'**
  String get sessions;

  /// No description provided for @sessionsActives.
  ///
  /// In fr, this message translates to:
  /// **'Sessions actives'**
  String get sessionsActives;

  /// No description provided for @deconnexionTousAppareils.
  ///
  /// In fr, this message translates to:
  /// **'Deconnexion de tous les appareils'**
  String get deconnexionTousAppareils;

  /// No description provided for @exportationDonnees.
  ///
  /// In fr, this message translates to:
  /// **'Exportation des donnees'**
  String get exportationDonnees;

  /// No description provided for @supprimerCompte.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer mon compte'**
  String get supprimerCompte;

  /// No description provided for @gererAbonnement.
  ///
  /// In fr, this message translates to:
  /// **'Gerer l abonnement'**
  String get gererAbonnement;

  /// No description provided for @configSasPay.
  ///
  /// In fr, this message translates to:
  /// **'Configuration SasPay'**
  String get configSasPay;

  /// No description provided for @supportEntreprise.
  ///
  /// In fr, this message translates to:
  /// **'Support enterprise'**
  String get supportEntreprise;

  /// No description provided for @infoSasPay.
  ///
  /// In fr, this message translates to:
  /// **'Informations SasPay'**
  String get infoSasPay;

  /// No description provided for @formuleActuelle.
  ///
  /// In fr, this message translates to:
  /// **'Formule actuelle'**
  String get formuleActuelle;

  /// No description provided for @statutAbonnement.
  ///
  /// In fr, this message translates to:
  /// **'Statut de l abonnement'**
  String get statutAbonnement;

  /// No description provided for @essaiGratuit.
  ///
  /// In fr, this message translates to:
  /// **'Essai gratuit'**
  String get essaiGratuit;

  /// No description provided for @joursRestants.
  ///
  /// In fr, this message translates to:
  /// **'Jours restants'**
  String get joursRestants;

  /// No description provided for @historiquePaiements.
  ///
  /// In fr, this message translates to:
  /// **'Historique des paiements'**
  String get historiquePaiements;

  /// No description provided for @historiqueFactures.
  ///
  /// In fr, this message translates to:
  /// **'Historique des factures'**
  String get historiqueFactures;

  /// No description provided for @renouvellement.
  ///
  /// In fr, this message translates to:
  /// **'Renouvellement'**
  String get renouvellement;

  /// No description provided for @changementFormule.
  ///
  /// In fr, this message translates to:
  /// **'Changement de formule'**
  String get changementFormule;

  /// No description provided for @resiliation.
  ///
  /// In fr, this message translates to:
  /// **'Resiliation'**
  String get resiliation;

  /// No description provided for @ajouterCollaborateur.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter un collaborateur'**
  String get ajouterCollaborateur;

  /// No description provided for @role.
  ///
  /// In fr, this message translates to:
  /// **'Role'**
  String get role;

  /// No description provided for @emailCollaborateur.
  ///
  /// In fr, this message translates to:
  /// **'Email du collaborateur'**
  String get emailCollaborateur;

  /// No description provided for @gererSessions.
  ///
  /// In fr, this message translates to:
  /// **'Gerer les sessions'**
  String get gererSessions;

  /// No description provided for @tousAppareils.
  ///
  /// In fr, this message translates to:
  /// **'Tous les appareils'**
  String get tousAppareils;

  /// No description provided for @confirmerDeconnexion.
  ///
  /// In fr, this message translates to:
  /// **'Etes-vous sûr de vous déconnecter de tous vos appareils ?'**
  String get confirmerDeconnexion;

  /// No description provided for @donneesPersonnelles.
  ///
  /// In fr, this message translates to:
  /// **'Données personnelles'**
  String get donneesPersonnelles;

  /// No description provided for @exportation.
  ///
  /// In fr, this message translates to:
  /// **'Exportation'**
  String get exportation;

  /// No description provided for @suppressionDefinitif.
  ///
  /// In fr, this message translates to:
  /// **'Suppression définitive'**
  String get suppressionDefinitif;

  /// No description provided for @confirmerSuppression.
  ///
  /// In fr, this message translates to:
  /// **'TOUTES vos données seront effacées (compte, portefeuille, opérations, budgets, épargne, informations entreprise). Cette action est définitive et ne peut pas être annulée.'**
  String get confirmerSuppression;

  /// No description provided for @resetPreferences.
  ///
  /// In fr, this message translates to:
  /// **'Réinitialiser les préférences'**
  String get resetPreferences;

  /// No description provided for @viderCache.
  ///
  /// In fr, this message translates to:
  /// **'Vider le cache'**
  String get viderCache;

  /// No description provided for @preferencesRemisesAZero.
  ///
  /// In fr, this message translates to:
  /// **'Tes préférences personnelles seront remises à zéro.'**
  String get preferencesRemisesAZero;

  /// No description provided for @profileSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Gérez votre compte et vos préférences'**
  String get profileSubtitle;

  /// No description provided for @personalInfo.
  ///
  /// In fr, this message translates to:
  /// **'Informations personnelles'**
  String get personalInfo;

  /// No description provided for @myInformation.
  ///
  /// In fr, this message translates to:
  /// **'Mes informations'**
  String get myInformation;

  /// No description provided for @nameAndEmail.
  ///
  /// In fr, this message translates to:
  /// **'Nom et adresse e-mail'**
  String get nameAndEmail;

  /// No description provided for @myBudgets.
  ///
  /// In fr, this message translates to:
  /// **'Mes budgets'**
  String get myBudgets;

  /// No description provided for @manageBudgets.
  ///
  /// In fr, this message translates to:
  /// **'Définissez et gérez vos budgets personnels'**
  String get manageBudgets;

  /// No description provided for @historyAndData.
  ///
  /// In fr, this message translates to:
  /// **'Historique et données'**
  String get historyAndData;

  /// No description provided for @viewHistory.
  ///
  /// In fr, this message translates to:
  /// **'Consultez votre historique et exportez vos rapports'**
  String get viewHistory;

  /// No description provided for @settings.
  ///
  /// In fr, this message translates to:
  /// **'Paramètres'**
  String get settings;

  /// No description provided for @accountSecurity.
  ///
  /// In fr, this message translates to:
  /// **'Sécurité du compte'**
  String get accountSecurity;

  /// No description provided for @securitySubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Mot de passe et paramètres de sécurité'**
  String get securitySubtitle;

  /// No description provided for @notificationsSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Consultez vos alertes financières'**
  String get notificationsSubtitle;

  /// No description provided for @logout.
  ///
  /// In fr, this message translates to:
  /// **'Se déconnecter'**
  String get logout;

  /// No description provided for @week.
  ///
  /// In fr, this message translates to:
  /// **'Semaine'**
  String get week;

  /// No description provided for @month.
  ///
  /// In fr, this message translates to:
  /// **'Mois'**
  String get month;

  /// No description provided for @returnToMonth.
  ///
  /// In fr, this message translates to:
  /// **'Revenir à ce mois'**
  String get returnToMonth;

  /// No description provided for @returnToToday.
  ///
  /// In fr, this message translates to:
  /// **'Revenir à aujourd’hui'**
  String get returnToToday;

  /// No description provided for @weeklyBudget.
  ///
  /// In fr, this message translates to:
  /// **'Budget hebdomadaire'**
  String get weeklyBudget;

  /// No description provided for @monthlyBudget.
  ///
  /// In fr, this message translates to:
  /// **'Budget mensuel'**
  String get monthlyBudget;

  /// No description provided for @budgetPageSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Garde le contrôle de tes dépenses par catégorie.'**
  String get budgetPageSubtitle;

  /// No description provided for @newBudget.
  ///
  /// In fr, this message translates to:
  /// **'Nouveau budget'**
  String get newBudget;

  /// No description provided for @passwordChangeEndsSessions.
  ///
  /// In fr, this message translates to:
  /// **'Le changement fermera les autres sessions.'**
  String get passwordChangeEndsSessions;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
