import 'dart:async';
import 'dart:collection';

class _CacheEntry<T> {
  final T value;
  final DateTime fetchedAt;
  final Duration freshTtl;
  final Duration staleTtl;

  const _CacheEntry({
    required this.value,
    required this.fetchedAt,
    required this.freshTtl,
    required this.staleTtl,
  });
}

/// Cache mémoire LRU intelligent avec stratégie Stale-While-Revalidate (SWR),
/// déduplication des requêtes concurrentes et invalidation ciblée par clé/préfixe.
///
/// Objectif : éviter de solliciter inutilement Supabase tout en gardant
/// l'application fraîche et réactive (avec rafraîchissement en arrière-plan).
class SmartCache {
  SmartCache._() : maxEntries = 250;

  static final SmartCache instance = SmartCache._();

  /// Crée une instance isolée (utile pour les tests unitaires).
  SmartCache.forTest({
    this.maxEntries = 250,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int maxEntries;
  DateTime Function() _clock = DateTime.now;

  final LinkedHashMap<String, _CacheEntry<dynamic>> _entries =
      LinkedHashMap<String, _CacheEntry<dynamic>>();
  final Map<String, Future<dynamic>> _inFlight = {};

  /// Permet de remplacer l'horloge en test pour vérifier les TTL de manière déterministe.
  void setClockForTest(DateTime Function() clock) {
    _clock = clock;
  }

  /// Nombre d'entrées actuellement en mémoire.
  int get length => _entries.length;

  /// Lit une valeur en cache si elle n'a pas dépassé `staleTtl` (sans requête réseau).
  T? peek<T>(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    final age = _clock().difference(entry.fetchedAt);
    if (age >= entry.staleTtl) {
      _entries.remove(key);
      return null;
    }
    _touch(key, entry);
    return entry.value as T;
  }

  /// Récupère une donnée depuis le cache ou via [fetcher] :
  /// - **Fraîche** (`age < freshTtl`) : retour immédiat, 0 requête réseau.
  /// - **Périmée mais utilisable** (`age < staleTtl`) : retour immédiat +
  ///   rafraîchissement silencieux en arrière-plan (`onRevalidated`).
  /// - **Absente / expirée / `forceRefresh == true`** : requête dédupliquée.
  /// - **Erreur réseau** : repli sur l'entrée en cache si elle existe encore.
  Future<T> getOrFetch<T>({
    required String key,
    required Future<T> Function() fetcher,
    required Duration freshTtl,
    Duration? staleTtl,
    bool forceRefresh = false,
    void Function(T freshValue)? onRevalidated,
  }) async {
    final effectiveStaleTtl = staleTtl ?? freshTtl;
    final entry = _entries[key];

    if (!forceRefresh && entry != null) {
      final age = _clock().difference(entry.fetchedAt);
      if (age < entry.freshTtl) {
        _touch(key, entry);
        return entry.value as T;
      }
      if (age < entry.staleTtl) {
        _touch(key, entry);
        _refreshInBackground<T>(
          key: key,
          fetcher: fetcher,
          freshTtl: freshTtl,
          staleTtl: effectiveStaleTtl,
          onRevalidated: onRevalidated,
        );
        return entry.value as T;
      }
    }

    if (!forceRefresh) {
      final ongoing = _inFlight[key];
      if (ongoing != null) {
        return await ongoing as T;
      }
    }

    final future = fetcher();
    _inFlight[key] = future;

    try {
      final value = await future;
      put<T>(
        key,
        value,
        freshTtl: freshTtl,
        staleTtl: effectiveStaleTtl,
      );
      return value;
    } catch (_) {
      if (entry != null) {
        _touch(key, entry);
        return entry.value as T;
      }
      rethrow;
    } finally {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    }
  }

  void _refreshInBackground<T>({
    required String key,
    required Future<T> Function() fetcher,
    required Duration freshTtl,
    required Duration staleTtl,
    void Function(T freshValue)? onRevalidated,
  }) {
    if (_inFlight.containsKey(key)) return;
    final future = fetcher();
    _inFlight[key] = future;

    future.then((value) {
      put<T>(
        key,
        value,
        freshTtl: freshTtl,
        staleTtl: staleTtl,
      );
      onRevalidated?.call(value);
    }).catchError((_) {
      // Échec silencieux en arrière-plan : on conserve la valeur existante.
    }).whenComplete(() {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    });
  }

  /// Insère ou met à jour directement une entrée en cache LRU.
  void put<T>(
    String key,
    T value, {
    required Duration freshTtl,
    Duration? staleTtl,
  }) {
    final effectiveStaleTtl =
        (staleTtl != null && staleTtl >= freshTtl) ? staleTtl : freshTtl;
    _entries.remove(key);
    _entries[key] = _CacheEntry<T>(
      value: value,
      fetchedAt: _clock(),
      freshTtl: freshTtl,
      staleTtl: effectiveStaleTtl,
    );
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  /// Supprime une clé précise du cache.
  void invalidate(String key) {
    _entries.remove(key);
  }

  /// Supprime toutes les clés commençant par [prefix].
  void invalidatePrefix(String prefix) {
    final keysToRemove =
        _entries.keys.where((k) => k.startsWith(prefix)).toList();
    for (final k in keysToRemove) {
      _entries.remove(k);
    }
  }

  /// Vide intégralement le cache mémoire (ex. déconnexion ou suppression de compte).
  void clearAll() {
    _entries.clear();
    _inFlight.clear();
  }

  void _touch(String key, _CacheEntry<dynamic> entry) {
    _entries.remove(key);
    _entries[key] = entry;
  }
}
