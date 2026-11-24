import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../categories/data/category.dart';
import '../data/admin_api.dart';
import '../data/admin_models.dart';

final adminStatsProvider = FutureProvider<AdminStats>((ref) => ref.read(adminApiProvider).stats());

/// Comptes, filtrés par une recherche dans l'email ("" : tous).
final adminUsersProvider = FutureProvider.family<List<AdminUser>, String>(
  (ref, query) => ref.read(adminApiProvider).users(query: query),
);

/// Journal d'activité, filtré par action (null : toutes).
final adminAuditProvider = FutureProvider.family<List<AuditEntry>, String?>(
  (ref, action) => ref.read(adminApiProvider).auditLogs(action: action),
);

final adminSettingsProvider = FutureProvider<List<AppSettingItem>>((ref) => ref.read(adminApiProvider).settings());

final adminCategoriesProvider = FutureProvider<List<Category>>((ref) => ref.read(adminApiProvider).commonCategories());
