import 'package:flutter/widgets.dart';
import 'model.dart';

class VardiScope extends InheritedNotifier<AppModel> {
  const VardiScope({super.key, required AppModel model, required super.child})
    : super(notifier: model);
  static AppModel of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<VardiScope>()!.notifier!;
  static AppModel read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<VardiScope>()!.notifier!;
}
