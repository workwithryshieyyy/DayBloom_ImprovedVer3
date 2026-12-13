import 'package:flutter/material.dart';

final dataChanged = ValueNotifier<int>(0);

void notifyDataChanged() => dataChanged.value++;

void showUndo(
  ScaffoldMessengerState messenger,
  String message,
  Future<void> Function() undo,
) {
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(message),
    duration: const Duration(seconds: 8),
    action: SnackBarAction(
      label: 'Undo',
      onPressed: () async {
        await undo();
        notifyDataChanged();
      },
    ),
  ));
}
