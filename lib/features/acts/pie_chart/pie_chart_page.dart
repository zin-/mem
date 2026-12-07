import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';

class PieChartPage extends StatelessWidget {
  final int memId;

  const PieChartPage({
    super.key,
    required this.memId,
  });

  @override
  Widget build(BuildContext context) => v(
        () => Scaffold(
          appBar: AppBar(),
        ),
        {'memId': memId},
      );
}
