import 'package:material_ui/material_ui.dart';

import 'ui/core/theme/app_theme.dart';
import 'ui/features/trainer/view_models/trainer_view_model.dart';
import 'ui/features/trainer/views/trainer_screen.dart';

void main() {
  runApp(const ChessTrainerApp());
}

class ChessTrainerApp extends StatefulWidget {
  const ChessTrainerApp({super.key});

  @override
  State<ChessTrainerApp> createState() => _ChessTrainerAppState();
}

class _ChessTrainerAppState extends State<ChessTrainerApp> {
  late final TrainerViewModel _trainerViewModel;

  @override
  void initState() {
    super.initState();
    _trainerViewModel = TrainerViewModel();
  }

  @override
  void dispose() {
    _trainerViewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chess Trainer',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      home: TrainerScreen(viewModel: _trainerViewModel),
    );
  }
}
