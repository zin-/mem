import 'package:flutter_test/flutter_test.dart';
import '../../entity_factories.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_entity.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'mem_service_test.mocks.dart';

@GenerateMocks([
  MemRepository,
  TargetRepository,
])
void main() {
  late MockMemRepository mockMemRepository;
  late MockTargetRepository mockTargetRepository;
  late MemService memService;

  setUp(() {
    MemService.resetSingleton();
    mockMemRepository = MockMemRepository();
    mockTargetRepository = MockTargetRepository();

    memService = MemService(
      memRepository: mockMemRepository,
      targetRepository: mockTargetRepository,
    );
  });

  group('MemService.save', () {
    group('_targetRepository.receive', () {
      test(
          'should call _targetRepository.receive when target is not null and value is not 0 and target is not SavedTargetEntity',
          () async {
        const testMemId = 1;
        final mem = MemViewData.newMem();
        final memItems = <MemItemEntityV1>[];
        final target = TargetEntityV1(
          Target(
            memId: null,
            targetType: TargetType.equalTo,
            targetUnit: TargetUnit.count,
            value: 10, // 0でない値
            period: Period.aDay,
          ),
        );
        final memRelations = <MemPrePostEntityV1>[];

        final savedMemEntity = savedMem(
            id: testMemId, name: 'Test Mem', createdAt: DateTime.now());

        final savedTarget = TargetEntity(
          testMemId,
          TargetType.equalTo,
          TargetUnit.count,
          10,
          Period.aDay,
          1,
          DateTime.now(),
          null,
          null,
        );

        when(mockMemRepository.receive(
          any,
          items: anyNamed('items'),
        )).thenAnswer((_) async => savedMemEntity);
        when(mockMemRepository.wastePrePosts(
          sourceMemId: anyNamed('sourceMemId'),
        )).thenAnswer((_) async => []);
        when(mockTargetRepository.waste(memId: anyNamed('memId')))
            .thenAnswer((_) async => []);
        when(mockTargetRepository.receive(any))
            .thenAnswer((_) async => savedTarget);

        final saved = (await memService.save((
          mem,
          memItems,
          target,
          memRelations,
        )))
            .$4;

        verify(mockTargetRepository.receive(any)).called(1);
        expect(saved.target?.memId, testMemId);
        expect(saved.target?.value, 10);
        expect(saved.target?.targetUnit, TargetUnit.count);
        expect(saved.target?.period, Period.aDay);
      });

      test('receive keeps secondsAfterLastAct', () async {
        const testMemId = 1;
        const seconds = 7200;
        final savedMemEntity = savedMem(
          id: testMemId,
          name: 'Test Mem',
          createdAt: DateTime.now(),
        );
        when(mockMemRepository.receive(
          any,
          items: anyNamed('items'),
        )).thenAnswer((_) async => savedMemEntity);
        when(mockMemRepository.wastePrePosts(
          sourceMemId: anyNamed('sourceMemId'),
        )).thenAnswer((_) async => []);
        when(mockTargetRepository.waste(memId: anyNamed('memId')))
            .thenAnswer((_) async => []);
        when(mockTargetRepository.receive(any)).thenAnswer(
          (_) async => TargetEntity(
            testMemId,
            TargetType.equalTo,
            TargetUnit.count,
            2,
            Period.aDay,
            1,
            DateTime.now(),
            null,
            null,
            secondsAfterLastAct: seconds,
          ),
        );

        await memService.save((
          MemViewData.newMem(),
          <MemItemEntityV1>[],
          TargetEntityV1(
            Target(
              memId: null,
              targetType: TargetType.equalTo,
              targetUnit: TargetUnit.count,
              value: 2,
              period: Period.aDay,
              secondsAfterLastAct: seconds,
            ),
          ),
          <MemPrePostEntityV1>[],
        ));

        final received = verify(mockTargetRepository.receive(captureAny))
            .captured
            .single as Target;
        expect(received.memId, testMemId);
        expect(received.secondsAfterLastAct, seconds);
      });

      test('should not call _targetRepository.receive when target is null',
          () async {
        const testMemId = 1;
        final mem = MemViewData.newMem();
        final memItems = <MemItemEntityV1>[];
        final target = null;
        final memRelations = <MemPrePostEntityV1>[];

        final savedMemEntity = savedMem(
          id: testMemId,
          name: 'Test Mem',
          createdAt: DateTime.now(),
          target: Target(
            memId: testMemId,
            targetType: TargetType.equalTo,
            targetUnit: TargetUnit.count,
            value: 9,
            period: Period.aDay,
          ),
        );

        when(mockMemRepository.receive(
          any,
          items: anyNamed('items'),
        )).thenAnswer((_) async => savedMemEntity);
        when(mockMemRepository.wastePrePosts(
          sourceMemId: anyNamed('sourceMemId'),
        )).thenAnswer((_) async => []);
        when(mockTargetRepository.waste(memId: anyNamed('memId')))
            .thenAnswer((_) async => []);

        final saved = (await memService.save((
          mem,
          memItems,
          target,
          memRelations,
        )))
            .$4;

        verifyNever(mockTargetRepository.receive(any));
        expect(saved.target, isNull);
      });

      test('should not call _targetRepository.receive when target value is 0',
          () async {
        const testMemId = 1;
        final mem = MemViewData.newMem();
        final memItems = <MemItemEntityV1>[];
        final target = TargetEntityV1(
          Target(
            memId: null,
            targetType: TargetType.equalTo,
            targetUnit: TargetUnit.count,
            value: 0, // 0の値
            period: Period.aDay,
          ),
        );
        final memRelations = <MemPrePostEntityV1>[];

        final savedMemEntity = savedMem(
          id: testMemId,
          name: 'Test Mem',
          createdAt: DateTime.now(),
          target: Target(
            memId: testMemId,
            targetType: TargetType.equalTo,
            targetUnit: TargetUnit.count,
            value: 9,
            period: Period.aDay,
          ),
        );

        when(mockMemRepository.receive(
          any,
          items: anyNamed('items'),
        )).thenAnswer((_) async => savedMemEntity);
        when(mockMemRepository.wastePrePosts(
          sourceMemId: anyNamed('sourceMemId'),
        )).thenAnswer((_) async => []);
        when(mockTargetRepository.waste(memId: anyNamed('memId')))
            .thenAnswer((_) async => []);

        final saved = (await memService.save((
          mem,
          memItems,
          target,
          memRelations,
        )))
            .$4;

        verifyNever(mockTargetRepository.receive(any));
        expect(saved.target, isNull);
      });

      test('replace updates a saved target', () async {
        const testMemId = 1;
        final existing = savedMem(
          id: testMemId,
          name: 'Test Mem',
          createdAt: DateTime.now(),
        );
        final savedTarget = TargetEntity(
          testMemId,
          TargetType.equalTo,
          TargetUnit.count,
          10,
          Period.aDay,
          1,
          DateTime.now(),
          null,
          null,
        );
        when(mockMemRepository.shipById(
          testMemId,
          loadLatestAct: true,
        )).thenAnswer((_) async => existing);
        when(mockMemRepository.replace(
          any,
          receivingItems: anyNamed('receivingItems'),
          routine: anyNamed('routine'),
          reminders: anyNamed('reminders'),
        )).thenAnswer((_) async => existing);
        when(mockTargetRepository.replace(any))
            .thenAnswer((_) async => savedTarget);

        final saved = (await memService.save((
          MemViewData.fromEntity(existing),
          <MemItemEntityV1>[],
          SavedTargetEntityV1.fromEntityV2(savedTarget),
          null,
        )))
            .$4;

        verify(mockTargetRepository.replace(any)).called(1);
        expect(saved.target?.value, 10);
      });
    });
  });
}
