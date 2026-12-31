import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/yapin_authorized_app.dart';
import '../workspace/workspace_controller.dart';

class AuthorizedAppsState {
  const AuthorizedAppsState({
    this.apps = const <YapinAuthorizedApp>[],
    this.loading = true,
    this.error,
  });

  final List<YapinAuthorizedApp> apps;
  final bool loading;
  final String? error;
}

final authorizedAppsControllerProvider =
    NotifierProvider<AuthorizedAppsController, AuthorizedAppsState>(
      AuthorizedAppsController.new,
    );

class AuthorizedAppsController extends Notifier<AuthorizedAppsState> {
  @override
  AuthorizedAppsState build() {
    Future<void>.microtask(() => load());
    return const AuthorizedAppsState();
  }

  Future<void> load() async {
    final repository = ref.read(workspaceRepositoryProvider);
    if (repository == null) {
      state = const AuthorizedAppsState(loading: false);
      return;
    }
    try {
      final apps = await repository.fetchAuthorizedApps().timeout(
        const Duration(seconds: 30),
      );
      if (!ref.mounted) return;
      state = AuthorizedAppsState(apps: apps, loading: false);
    } catch (error) {
      if (!ref.mounted) return;
      state = AuthorizedAppsState(
        loading: false,
        error: 'Could not load authorized apps: $error',
      );
    }
  }

  Future<void> revoke(YapinAuthorizedApp app) async {
    final repository = ref.read(workspaceRepositoryProvider);
    if (repository == null) return;
    final previous = state.apps;
    state = AuthorizedAppsState(
      apps: previous.where((item) => item.appId != app.appId).toList(),
      loading: false,
    );
    try {
      await repository
          .revokeAuthorizedApp(app.appId)
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      if (!ref.mounted) return;
      state = AuthorizedAppsState(
        apps: previous,
        loading: false,
        error: 'Could not revoke ${app.name}: $error',
      );
    }
  }
}
