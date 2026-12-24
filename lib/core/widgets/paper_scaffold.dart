import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Standard warm-paper screen wrapper matching the Lal Khata notebook aesthetic.
class PaperScaffold extends StatelessWidget {
  const PaperScaffold({
    super.key,
    required this.header,
    required this.body,
    this.bottomBar,
  });

  final Widget header;
  final Widget body;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          header,
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: bottomBar,
    );
  }
}
