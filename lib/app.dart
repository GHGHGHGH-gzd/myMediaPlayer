import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'app_bootstrap.dart';
import 'core/constants.dart';
import 'core/theme.dart';
import 'data/remote/error_mapper.dart';
import 'services/audio/playback_coordinator.dart';
import 'state/play_queue_notifier.dart';
import 'state/playback_state_notifier.dart';
import 'state/user_playlist_notifier.dart';
import 'ui/pages/main_shell.dart';
import 'ui/pages/splash_page.dart';

/// 应用根组件：启动装配期间展示启动页；装配完成后注入三个状态层 ChangeNotifier 与依赖容器。
class MusePlayApp extends StatefulWidget {
  const MusePlayApp({super.key});

  @override
  State<MusePlayApp> createState() => _MusePlayAppState();
}

class _MusePlayAppState extends State<MusePlayApp> {
  late Future<AppDependencies> _future = AppBootstrap.create();

  void _retry() {
    setState(() {
      _future = AppBootstrap.create();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppDependencies>(
      future: _future,
      builder: (context, snapshot) {
        final deps = snapshot.data;
        if (deps == null) {
          return MaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('zh', 'CN')],
            home: SplashPage(
              errorMessage: snapshot.hasError ? ErrorMapper.messageOf(snapshot.error!) : null,
              onRetry: snapshot.hasError ? _retry : null,
            ),
          );
        }
        return MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayQueueNotifier>.value(value: deps.playQueue),
            ChangeNotifierProvider<PlaybackStateNotifier>.value(value: deps.playbackState),
            ChangeNotifierProvider<UserPlaylistNotifier>.value(value: deps.userPlaylist),
            Provider<AppDependencies>.value(value: deps),
            Provider<PlaybackCoordinator>.value(value: deps.coordinator),
          ],
          child: MaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('zh', 'CN')],
            home: const MainShell(),
          ),
        );
      },
    );
  }
}
