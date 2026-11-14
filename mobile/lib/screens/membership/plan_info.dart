import 'package:flutter/material.dart';

class PlanInfo {
  final String key;
  final String title;
  final int price;
  final String members;
  final String tagline;
  final Color color;
  final IconData icon;
  final List<String> perks;
  const PlanInfo({
    required this.key, required this.title, required this.price, required this.members,
    required this.tagline, required this.color, required this.icon, required this.perks,
  });
}

const kPlans = <PlanInfo>[
  PlanInfo(
    key: 'free', title: 'FREE', price: 0, members: '4 Members', tagline: '1 owner + 3 members',
    color: Color(0xFF2E9E5B), icon: Icons.family_restroom_rounded,
    perks: ['Up to 4 family members', 'Live location sharing', 'SOS alerts and trusted contacts', 'No payment needed'],
  ),
  PlanInfo(
    key: 'premium', title: 'PREMIUM', price: 199, members: '4 + 4 = 8 Members', tagline: 'per year',
    color: Color(0xFF1E6FE8), icon: Icons.workspace_premium_rounded,
    perks: ['4 base + 4 extra = 8 members', 'Valid for 365 days', 'Everything in Free', 'One payment by the family owner'],
  ),
  PlanInfo(
    key: 'premium_plus', title: 'PREMIUM PLUS', price: 299, members: '4 + 8 = 12 Members', tagline: 'per year',
    color: Color(0xFF7B2FF7), icon: Icons.diamond_rounded,
    perks: ['4 base + 8 extra = 12 members', 'Valid for 365 days', 'Everything in Free', 'One payment by the family owner'],
  ),
];

PlanInfo planInfo(String key) => kPlans.firstWhere((p) => p.key == key, orElse: () => kPlans.first);
int planRank(String k) => k == 'premium_plus' ? 2 : (k == 'premium' ? 1 : 0);