// lib/models/upgrade.dart
// Importé depuis constants au lieu de models

class Upgrade {
  final String id;
  final String name;
  final String description;
  final double baseCost;
  final int maxLevel;
  final int requiredLevel;
  int level;
  
  Upgrade({
    required this.id,
    required this.name,
    required this.description,
    required this.baseCost,
    required this.maxLevel,
    this.requiredLevel = 1,
    this.level = 0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'level': level,
  };
  
}
