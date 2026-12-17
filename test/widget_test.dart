import 'package:flutter_test/flutter_test.dart';
import 'package:ujing_clean/models/models.dart';

void main() {
  group('WashOrder.fromJson', () {
    test('parses status, prices and add-ons from the U净 order detail payload', () {
      final order = WashOrder.fromJson({
        'orderId': '123456',
        'orderNo': 'W20261216001',
        'status': 40,
        'deviceNo': '03',
        'deviceTypeId': 2,
        'deviceTypeName': '滚筒洗衣机',
        'storeName': '云栖公寓 3 号楼',
        'workModelName': '普通洗',
        'payPrice': 3.8,
        'createAt': '2026-12-16 15:00:00',
        'remainTime': 900,
        'wp_order': {
          'totalPrice': 250,
          'programs': [
            {'type': 1, 'name': '标准装', 'isSelected': true, 'price': 100},
            {'type': 2, 'name': '除菌液', 'isSelected': true, 'price': 150},
            {'type': 3, 'name': '不添加', 'isSelected': false, 'price': 0},
          ],
        },
      });

      expect(order.orderId, '123456');
      expect(order.status, 40);
      expect(order.statusLabel, '运行中');
      expect(order.isRunning, isTrue);
      expect(order.isActive, isTrue);
      expect(order.canPay, isFalse);
      expect(order.payPrice, 3.8);
      expect(order.addOnPrice, 2.5);
      expect(order.totalPrice, 6.3);
      expect(order.addOns.length, 2);
      expect(order.titleName, '普通洗');
      expect(order.effectiveWashDeadline, isNotNull);
      final remain = order.remainSecondsAt(order.fetchedAt.add(const Duration(seconds: 60)));
      expect(remain, inInclusiveRange(838, 842));
    });

    test('unpaid orders expire two minutes after creation', () {
      final order = WashOrder.fromJson({
        'orderId': '9',
        'status': 10,
        'payPrice': 3,
        'createAt': '2026-12-16 15:00:00',
      });
      final deadline = order.effectivePayDeadline!;
      expect(deadline.difference(DateTime(2026, 12, 16, 15, 0)).inSeconds, 120);
      expect(order.paySecondsAt(deadline.subtract(const Duration(seconds: 30))), 30);
      expect(order.paySecondsAt(deadline.add(const Duration(seconds: 30))), 0);
    });
  });

  test('CachedDevice survives a JSON cache round-trip', () {
    final device = CachedDevice(
      deviceId: 'mock-01',
      deviceNo: '03',
      storeName: '云栖公寓 3 号楼',
      storeId: 's1',
      deviceTypeId: 2,
      deviceTypeName: '滚筒洗衣机',
      alias: '宿舍楼下',
      lastSeenAt: DateTime(2026, 12, 16, 12),
      lastUsedAt: DateTime(2026, 12, 16, 11, 30),
      lastProgramName: '普通洗',
      lastPrice: 3.8,
      lastPrograms: ProgramInfo(
        deviceId: 'mock-01',
        deviceNo: '03',
        deviceTypeId: 2,
        deviceTypeName: '滚筒洗衣机',
        moduleType: 2,
        type: 1,
        storeId: 's1',
        storeName: '云栖公寓 3 号楼',
        programs: const [
          WashProgram(
            workModelId: 1,
            name: '普通洗',
            basePrice: 5,
            promoPrice: 3.8,
            isPromotion: true,
            isDefault: true,
            features: [
              LiquidFeature(
                key: 'wp_detergentGearId',
                name: '洗衣液',
                status: 1,
                options: [
                  LiquidOption(id: '101', name: '标准装', price: 1, promoPrice: 0, isPromotion: false, isDefault: true),
                ],
              ),
            ],
          ),
        ],
        fetchedAt: DateTime(2026, 12, 16, 12),
      ),
    );

    final restored = CachedDevice.fromJson(device.toJson());
    expect(restored.deviceId, 'mock-01');
    expect(restored.alias, '宿舍楼下');
    expect(restored.lastPrograms!.programs.single.name, '普通洗');
    expect(restored.lastPrograms!.programs.single.price, 3.8);
    expect(restored.lastPrograms!.programs.single.features.single.defaultOption!.name, '标准装');
    expect(restored.lastUsedAt, DateTime(2026, 12, 16, 11, 30));
  });

  test('NearbyStore parses stores/near payload and device tags', () {
    final store = NearbyStore.fromJson({
      'id': '68789c83b05aff289efd8a45',
      'name': '星河盟客公寓-3楼',
      'coordinates': [113.25943, 23.13237],
      'deviceNum': 3,
      'distance': 0.62,
      'reservationEnabled': true,
      'serviceSubjectId': 26274,
      'serviceSubject': {
        'id': 26274,
        'name': '星河盟客',
        'address': '星河亚洲金融中心三楼',
      },
      'storeInfo': [
        {'access': 3, 'category': 1, 'name': '洗', 'num': 3},
        {'access': 1, 'category': 3, 'name': '烘', 'num': 2},
      ],
    });
    expect(store.id, '68789c83b05aff289efd8a45');
    expect(store.name, '星河盟客公寓-3楼');
    expect(store.serviceSubjectName, '星河盟客');
    expect(store.address, '星河亚洲金融中心三楼');
    expect(store.distance, 0.62);
    expect(store.longitude, 113.25943);
    expect(store.latitude, 23.13237);
    expect(store.badges.map((b) => b.label).toList(), ['洗衣', '烘干']);
    expect(store.badges.first.num, 3);

    final tagged = store.copyWith(
      tags: [
        StoreDeviceTag.fromJson({'deviceTypeId': 2, 'deviceTypeName': '滚筒机', 'totalNum': 3, 'idleNum': 2}),
        StoreDeviceTag.fromJson({'deviceTypeId': 3, 'deviceTypeName': '烘干机', 'totalNum': 2, 'idleNum': 0})
            .copyWith(waitTime: 12),
      ],
    );
    expect(tagged.tags.first.label, '滚筒机');
    expect(tagged.tags.first.idleNum, 2);
    expect(tagged.tags.last.waitTime, 12);
  });

  test('reservation device keeps synthetic cache key when programs have no machine id', () {
    final key = CachedDevice.reservationId('store-1', 2);
    final device = CachedDevice(
      deviceId: key,
      deviceNo: '--',
      storeId: 'store-1',
      storeName: '星河盟客公寓-3楼',
      deviceTypeId: 2,
      deviceTypeName: '滚筒机',
      lastSeenAt: DateTime(2026, 12, 17, 10),
    );
    expect(device.isReservation, isTrue);
    expect(device.defaultAlias, '星河盟客公寓-3楼 · 滚筒机');

    final info = ProgramInfo.fromJson({
      'deviceId': '',
      'deviceTypeId': 2,
      'deviceTypeName': '滚筒机',
      'moduleType': 0,
      'type': 1,
      'storeId': 'store-1',
      'storeName': '星河盟客公寓-3楼',
      'deviceWashModel': [
        {'workModelId': 1, 'workModelName': '普通洗', 'basePrice': 450, 'isDefault': 1},
      ],
    });
    final updated = CachedDevice.fromProgramInfo(info, previous: device);
    expect(updated.deviceId, key);
    expect(updated.isReservation, isTrue);
    expect(updated.deviceTypeName, '滚筒机');
    expect(updated.lastPrograms!.programs.single.name, '普通洗');
  });

  test('non-reservation store derives device tags from storeInfo badges', () {
    final store = NearbyStore.fromJson({
      'id': 'store-non-res',
      'name': '南苑6栋-5楼',
      'deviceNum': 17,
      'storeInfo': [
        {'access': 16, 'category': 1, 'name': '洗', 'num': 17},
      ],
    });
    expect(store.reservationEnabled, isFalse);
    final tags = store.derivedTags;
    expect(tags.length, 1);
    expect(tags.first.deviceTypeId, 1);
    expect(tags.first.label, '波轮机');
    expect(tags.first.totalNum, 17);
    expect(tags.first.idleNum, 16);

    final dryer = NearbyStore.fromJson({
      'id': 'store-dry',
      'name': '干衣房',
      'storeInfo': [
        {'access': 0, 'category': 2, 'name': '烘', 'num': 4},
      ],
    });
    expect(dryer.derivedTags.single.deviceTypeId, 6);
    expect(dryer.derivedTags.single.label, '大容量烘干机');
    expect(isDryerType(6), isTrue);
    expect(isDryerType(1), isFalse);
  });

  test('KnownMachine uses server device type names and display number', () {
    final machine = KnownMachine(
      deviceId: 'cf4e0b5034911d2dd0c9c45b37fa1c6e',
      deviceNo: ' 515 ',
      storeId: 'store-1',
      storeName: '南苑6栋-5楼',
      deviceTypeId: 1,
      deviceTypeName: '',
      lastUsedAt: DateTime(2026, 12, 17, 0, 53),
      cached: false,
    );
    expect(machine.displayNo, '515');
    expect(machine.typeLabel, '波轮机');
    expect(deviceTypeLabel(11), '6.5kg 波轮机');
  });
}
