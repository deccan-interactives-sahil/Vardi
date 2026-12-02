import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../app/scope.dart';
import '../../core/catalog.dart';
import '../../core/ui.dart';

class FoodItem {
  const FoodItem(
    this.name,
    this.grams,
    this.rupeesPer100,
    this.energy,
    this.protein,
  );
  final String name;
  final int grams;
  final double rupeesPer100, energy, protein;
  double get cost => grams * rupeesPer100 / 100;
  FoodItem portion(double factor) => FoodItem(
    name,
    (grams * factor / 5).round() * 5,
    rupeesPer100,
    energy,
    protein,
  );
}

List<FoodItem> mealPlan(
  String region,
  int budget,
  String diet,
  double portion,
) {
  final list = <FoodItem>[
    switch (region) {
      'South India' => const FoodItem('Idli and sambar', 300, 8, 115, 4),
      'North India' => const FoodItem('Dalia with milk', 270, 9, 113, 4),
      _ => const FoodItem('Poha with peanuts', 250, 9, 152, 4),
    },
    switch (region) {
      'Maharashtra' => const FoodItem('Bhakri and pithla', 320, 8, 138, 5),
      'South India' => const FoodItem('Rice, dal and poriyal', 350, 10, 130, 5),
      _ => const FoodItem('Roti with chana', 320, 9, 158, 6),
    },
    const FoodItem('Seasonal vegetables', 220, 10, 52, 2),
    const FoodItem('Curd', 150, 8, 65, 3.5),
    if (budget >= 150) const FoodItem('Seasonal fruit', 150, 12, 59, .5),
    if (budget >= 150 && diet == 'egg')
      const FoodItem('Eggs', 100, 16, 143, 13),
    if (budget >= 150 && diet == 'nonveg')
      const FoodItem('Cooked chicken', 110, 28, 170, 27),
    if (budget >= 150 && diet == 'veg')
      const FoodItem('Cooked chickpeas', 150, 10, 164, 9),
    if (budget >= 200 && diet == 'veg')
      const FoodItem('Paneer', 80, 40, 265, 18),
    if (budget >= 200 && diet != 'veg')
      const FoodItem('Roasted chana', 85, 18, 360, 17),
  ];
  final spend = list.fold<double>(0, (sum, r) => sum + r.cost);
  final goal = math.min(portion, budget / spend);
  return list.map((r) => r.portion(goal)).toList();
}

double? calorieEstimate(Candidate p) {
  if (p.age == null || p.age! < 18 || p.height == null || p.weight == null)
    return null;
  return (10 * p.weight! +
          6.25 * p.height! -
          5 * p.age! +
          (p.sex == 'M' ? 5 : -161)) *
      (1.25 + .08 * (p.days - 3));
}

class FoodPage extends StatefulWidget {
  const FoodPage({super.key});
  @override
  State<FoodPage> createState() => _FoodState();
}

class _FoodState extends State<FoodPage> {
  String region = 'Maharashtra';
  int budget = 100;
  double portion = 1;
  @override
  void initState() {
    super.initState();
    final saved = VardiScope.read(context).data('meta', 'food');
    region = saved['region'] as String? ?? region;
    budget = saved['budget'] as int? ?? budget;
    portion = number(saved['portion']) ?? 1;
  }

  void save() {
    VardiScope.read(context).store('meta', 'food', {
      'region': region,
      'budget': budget,
      'portion': portion,
    });
  }

  @override
  Widget build(BuildContext c) {
    final p = VardiScope.of(c).candidate!,
        list = mealPlan(region, budget, p.diet, portion),
        kcal = calorieEstimate(p);
    final cost = list.fold<double>(0, (sum, row) => sum + row.cost);
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Nutrition and recovery'))),
      body: PageBody(
        children: [
          const PageTitle(
            'Fuel for training',
            'Adjust portions and budget using local Indian meal ideas.',
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField(
                  initialValue: region,
                  decoration: InputDecoration(
                    labelText: tr(c, 'Regional meals'),
                  ),
                  items: [
                    for (final r in [
                      'Maharashtra',
                      'North India',
                      'South India',
                    ])
                      DropdownMenuItem(value: r, child: Text(tr(c, r))),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => region = v);
                      save();
                    }
                  },
                ),
                space(12),
                Text(tr(c, 'Daily food budget'), style: c.type.titleMedium),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final b in [100, 150, 200])
                      ChoiceChip(
                        label: Text('₹$b'),
                        selected: budget == b,
                        onSelected: (_) {
                          setState(() => budget = b);
                          save();
                        },
                      ),
                  ],
                ),
                space(8),
                Text(
                  tr(c, 'Serving scale {percent}%', {
                    'percent': (portion * 100).round(),
                  }),
                ),
                Slider(
                  min: .65,
                  max: 1.5,
                  divisions: 17,
                  value: portion,
                  onChanged: (v) => setState(() => portion = v),
                  onChangeEnd: (_) => save(),
                ),
              ],
            ),
          ),
          space(),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(c, 'Estimated meal costs'), style: c.type.titleMedium),
                space(8),
                for (final e in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(c, e.name)),
                    subtitle: Text('${e.grams} g'),
                    trailing: Text('₹${e.cost.toStringAsFixed(0)}'),
                  ),
                Text(
                  tr(c, 'About ₹{cost} total · prices vary locally', {
                    'cost': cost.toStringAsFixed(0),
                  }),
                  style: c.type.labelLarge,
                ),
              ],
            ),
          ),
          space(),
          if (kcal != null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Metric(
                    '${(kcal / 50).round() * 50} kcal',
                    'Estimated adult maintenance',
                  ),
                  Text(
                    tr(
                      c,
                      'Adults can combine regular meals with a protein source, carbohydrates, vegetables and adequate water to support training.',
                    ),
                  ),
                  Text(
                    tr(c, 'Suggested protein range: {low}–{high} g/day', {
                      'low': (p.weight! * 1.2).round(),
                      'high': (p.weight! * 1.6).round(),
                    }),
                  ),
                ],
              ),
            )
          else
            Panel(
              child: Text(
                tr(
                  c,
                  'For candidates under 18 or with incomplete measurements, Vardi gives general food guidance. Ask a qualified professional for individual nutritional advice.',
                ),
              ),
            ),
          space(15),
          const LineTitle('Hydration and sleep'),
          Text(
            tr(
              c,
              'Drink regularly, adjust for heat and sweat, and plan a regular sleep schedule. Ease back if you are ill, in pain or unusually fatigued.',
            ),
          ),
        ],
      ),
    );
  }
}
