import 'package:go_router/go_router.dart';

import '../logic/session_controller.dart';
import '../ui/home/home_screen.dart';
import '../ui/quiz/quiz_screen.dart';
import '../ui/review/review_screen.dart';
import '../ui/session_setup/session_setup_screen.dart';
import '../ui/session_summary/session_summary_screen.dart';

final GoRouter appRouter = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: '/setup',
      builder: (context, state) =>
          SessionSetupScreen(initialType: state.extra as String?),
    ),
    GoRoute(
      path: '/quiz',
      builder: (context, state) =>
          QuizScreen(config: state.extra as SessionConfig),
    ),
    GoRoute(
      path: '/summary',
      builder: (context, state) => const SessionSummaryScreen(),
    ),
    GoRoute(
      path: '/review',
      builder: (context, state) => const ReviewScreen(),
    ),
  ],
);
