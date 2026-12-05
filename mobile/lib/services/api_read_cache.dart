/// Petite mémoire vive TTL pour les réponses GET de l’API.
///
/// Les mutations et le cache persistant hors-ligne restent gérés séparément.
class ApiReadCache {
  ApiReadCache({
    this.ttl = const Duration(seconds: 10),
    this.maxEntries = 128,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration ttl;
  final int maxEntries;
  final DateTime Function() _clock;
  final Map<String, _ApiReadCacheEntry> _entries = {};

  Object? read(String key) {
    final entry = _entries.remove(key);
    if (entry == null || !entry.expiresAt.isAfter(_clock())) return null;

    // Réinsérer la clé en fin de Map pour conserver un LRU simple.
    _entries[key] = entry;
    return entry.value;
  }

  void write(String key, Object? value) {
    _entries.remove(key);
    _entries[key] = _ApiReadCacheEntry(value, _clock().add(ttl));
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void clear() => _entries.clear();

  int get length => _entries.length;
}

class _ApiReadCacheEntry {
  const _ApiReadCacheEntry(this.value, this.expiresAt);

  final Object? value;
  final DateTime expiresAt;
}
