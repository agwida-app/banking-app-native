import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:banking_app/models/offer.dart';
import 'package:banking_app/models/subscription.dart';

void main() {
  test('only the annual plan is sellable, at 99', () {
    expect(subPlans.length, 1);
    expect(subPlans.first.id, '1y');
    expect(subPlans.first.price, 99);
    expect(trialDays, 3);
  });

  test('legacy plans keep their price for revenue, trials and gifts are free', () {
    expect(planPrice('1y'), 99);
    expect(planPrice('1m'), 45);
    expect(planPrice('12m'), 475);
    expect(planPrice('trial'), 0);
    expect(planPrice('gift'), 0);
    expect(planPrice('unknown'), 0);
  });

  test('audience matching', () {
    expect(audienceMatches('all', 'trial'), isTrue);
    expect(audienceMatches('trial', 'trial'), isTrue);
    expect(audienceMatches('trial', 'paid'), isFalse);
    expect(audienceMatches('paid', 'paid'), isTrue);
    expect(audienceMatches('expired', 'expired'), isTrue);
    expect(audienceMatches('expired', 'none'), isTrue);
    expect(audienceMatches('expired', 'paid'), isFalse);
  });

  test('offers: active, not expired, right audience', () {
    final future = Timestamp.fromDate(DateTime.now().add(const Duration(days: 3)));
    final past = Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 1)));
    final live = Offer.fromDoc('a', {'title': 't', 'body': 'b', 'audience': 'paid', 'active': true, 'endsAt': future});
    expect(live.visibleTo('paid'), isTrue);
    expect(live.visibleTo('trial'), isFalse);
    expect(Offer.fromDoc('b', {'title': 't', 'body': 'b', 'active': false}).visibleTo('paid'), isFalse);
    final ended = Offer.fromDoc('c', {'title': 't', 'body': 'b', 'active': true, 'endsAt': past});
    expect(ended.expired, isTrue);
    expect(ended.visibleTo('paid'), isFalse);
    expect(Offer.fromDoc('d', {'title': 't', 'body': 'b'}).visibleTo('none'), isTrue);
  });

  test('daysLeft of a subscription', () {
    final s = Subscription.fromDoc('x', {'plan': trialPlanId, 'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(days: 3)))});
    expect(s.daysLeft, inInclusiveRange(2, 3));
    final old = Subscription.fromDoc('y', {'plan': '1y', 'expiresAt': Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 2)))});
    expect(old.daysLeft! <= 0, isTrue);
  });
}
