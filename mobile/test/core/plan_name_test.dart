import 'package:flutter_test/flutter_test.dart';
import 'package:gameall_club_mobile/core/utils/plan_name.dart';

void main() {
  test('drops the court part older plans carry', () {
    expect(plainPlanName('Test - Badminton Court 2, Badminton Court 3, Badminton Court 1'), 'Test');
    expect(plainPlanName('Monthly Membership - Court A'), 'Monthly Membership');
  });
  test('leaves other names alone', () {
    expect(plainPlanName('Pro - Elite'), 'Pro - Elite');
    expect(plainPlanName('Weekend Plan'), 'Weekend Plan');
  });
}
