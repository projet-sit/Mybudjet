import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../transactions/quick_add_sheet.dart';

class NotificationDetectionScreen extends StatefulWidget {
  const NotificationDetectionScreen({super.key});

  @override
  State<NotificationDetectionScreen> createState() =>
      _NotificationDetectionScreenState();
}

class _NotificationDetectionScreenState
    extends State<NotificationDetectionScreen>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('mybudget/notification_detection');
  bool _loading = true;
  bool _available = false;
  bool _enabled = false;
  bool _accessGranted = false;
  List<_SourceApp> _apps = [];
  Set<String> _selected = {};
  List<_DetectedPayment> _candidates = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final available =
          await _channel.invokeMethod<bool>('isAvailable') ?? false;
      if (!available) {
        if (mounted) {
          setState(() {
            _available = false;
            _loading = false;
          });
        }
        return;
      }
      final results = await Future.wait<Object?>([
        _channel.invokeMethod<bool>('isAccessGranted'),
        _channel.invokeMethod<bool>('getEnabled'),
        _channel.invokeMethod<List<dynamic>>('listApps'),
        _channel.invokeMethod<List<dynamic>>('getSelectedPackages'),
        _channel.invokeMethod<String>('getCandidates'),
      ]);
      final rawCandidates = jsonDecode(results[4] as String) as List<dynamic>;
      final apps = (results[2] as List<dynamic>)
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (app) =>
                _SourceApp(app['package'] as String, app['label'] as String),
          )
          .toList();
      final selected = (results[3] as List<dynamic>)
          .whereType<String>()
          .toSet();
      final preferences = await SharedPreferences.getInstance();
      final suggestionHandled =
          preferences.getBool('notification_detection.ca_se_paye_suggested') ??
          false;
      final matches = apps.where((app) => app.isCaSePaye);
      final suggestedApp = matches.isEmpty ? null : matches.first;
      if (!suggestionHandled && suggestedApp != null) {
        selected.add(suggestedApp.packageName);
        await _channel.invokeMethod<void>('setSelectedPackages', {
          'packages': selected.toList(),
        });
        await preferences.setBool(
          'notification_detection.ca_se_paye_suggested',
          true,
        );
      }
      if (!mounted) return;
      setState(() {
        _available = true;
        _accessGranted = results[0] as bool? ?? false;
        _enabled = results[1] as bool? ?? false;
        _apps = apps
          ..sort((a, b) {
            if (a.isCaSePaye != b.isCaSePaye) return a.isCaSePaye ? -1 : 1;
            return a.label.toLowerCase().compareTo(b.label.toLowerCase());
          });
        _selected = selected;
        _candidates = rawCandidates
            .whereType<Map<String, dynamic>>()
            .map(_DetectedPayment.fromJson)
            .toList();
        _loading = false;
        _error = null;
      });
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message ?? 'Fonctionnalité indisponible.';
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Impossible de charger la détection.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _toggleEnabled(bool value) async {
    if (value && _selected.isEmpty) {
      _showMessage('Choisis au moins une application source.');
      return;
    }
    await _channel.invokeMethod<void>('setEnabled', {'enabled': value});
    if (value && !_accessGranted) {
      await _channel.invokeMethod<bool>('openSettings');
    }
    await _load();
  }

  Future<void> _toggleSource(_SourceApp app, bool selected) async {
    final next = {..._selected};
    if (selected) {
      next.add(app.packageName);
    } else {
      next.remove(app.packageName);
    }
    await _channel.invokeMethod<void>('setSelectedPackages', {
      'packages': next.toList(),
    });
    if (mounted) setState(() => _selected = next);
  }

  Future<void> _review(_DetectedPayment candidate) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => QuickAddSheet(
        initialAmountXof: candidate.amountXof,
        initialType: candidate.type,
        onSaved: () => _dismiss(candidate.id),
      ),
    );
  }

  Future<void> _dismiss(String id) async {
    await _channel.invokeMethod<void>('dismissCandidate', {'id': id});
    if (mounted) {
      setState(
        () => _candidates.removeWhere((candidate) => candidate.id == id),
      );
    }
  }

  void _showMessage(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Détection des paiements')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Détection des paiements')),
      body: !_available
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Cette fonctionnalité est disponible uniquement dans la version installée directement (APK).',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fonctionnement et confidentialité',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Android donne à ce service accès aux notifications de l’appareil. MyBudget analyse uniquement les applications que tu sélectionnes, sur ce téléphone. Le texte brut est traité temporairement, jamais enregistré ni envoyé. Seuls le montant détecté, le type et l’application source restent en attente de ta confirmation.',
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Les détections peuvent se tromper ou ne pas reconnaître certains formats. Vérifie chaque montant avant de l’ajouter.',
                        ),
                      ],
                    ),
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  title: const Text('Détecter des paiements'),
                  subtitle: Text(
                    _accessGranted
                        ? 'Accès aux notifications accordé'
                        : 'Android demandera une autorisation dans ses réglages',
                  ),
                  value: _enabled,
                  onChanged: _toggleEnabled,
                ),
                if (!_accessGranted)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await _channel.invokeMethod<bool>('openSettings');
                      },
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Ouvrir les réglages Android'),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                  child: Text(
                    'Applications surveillées',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (_apps.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Aucune application compatible installée.'),
                  )
                else
                  ..._apps.map(
                    (app) => CheckboxListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(app.label),
                      subtitle: Text(
                        app.isCaSePaye
                            ? 'Application recommandée · ${app.packageName}'
                            : app.packageName,
                        style: theme.textTheme.bodySmall,
                      ),
                      value: _selected.contains(app.packageName),
                      onChanged: (value) => _toggleSource(app, value ?? false),
                    ),
                  ),
                if (_candidates.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'À vérifier (${_candidates.length})',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  ..._candidates.map(
                    (candidate) => Card(
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(
                          '${candidate.type == 'income' ? 'Entrée' : 'Dépense'} · ${candidate.amountXof} FCFA',
                        ),
                        subtitle: Text(
                          'Détecté depuis ${candidate.source}. Vérifie avant l’ajout.',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) => value == 'add'
                              ? _review(candidate)
                              : _dismiss(candidate.id),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'add',
                              child: Text('Vérifier et ajouter'),
                            ),
                            PopupMenuItem(
                              value: 'ignore',
                              child: Text('Ignorer'),
                            ),
                          ],
                        ),
                        onTap: () => _review(candidate),
                      ),
                    ),
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SourceApp {
  _SourceApp(this.packageName, this.label)
    : normalizedLabel = _normalizeLabel(label);

  final String packageName;
  final String label;
  final String normalizedLabel;
  bool get isCaSePaye => normalizedLabel.contains('ca se paye');

  static String _normalizeLabel(String value) => value
      .toLowerCase()
      .replaceAll('ç', 'c')
      .replaceAll('à', 'a')
      .replaceAll('é', 'e')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}

class _DetectedPayment {
  const _DetectedPayment({
    required this.id,
    required this.amountXof,
    required this.type,
    required this.source,
  });

  final String id;
  final int amountXof;
  final String type;
  final String source;

  factory _DetectedPayment.fromJson(Map<String, dynamic> json) =>
      _DetectedPayment(
        id: json['id'] as String,
        amountXof: (json['amount'] as num).toInt(),
        type: json['type'] as String,
        source: json['source'] as String,
      );
}
