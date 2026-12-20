import 'package:mem/features/acts/counter/act_counter_entity.dart';
import 'package:mem/features/acts/counter/act_counter_repository.dart';

class SilentActCounterRepository extends ActCounterRepository {
  @override
  Future<void> replace(ActCounterEntity entity) async {}
}
