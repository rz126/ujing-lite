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
}
