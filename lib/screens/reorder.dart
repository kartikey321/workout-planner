import 'package:material_ui/material_ui.dart';

/// A sheet for dragging [items] into a new order. However it is closed, it
/// returns the order as it then stands.
Future<List<T>> showReorderSheet<T extends Object>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T) label,
}) async {
  final order = [...items];
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragging a row down must not drag the sheet closed.
    enableDrag: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: order.length,
                onReorderItem: (from, to) =>
                    setState(() => order.insert(to, order.removeAt(from))),
                itemBuilder: (context, i) => ListTile(
                  key: ObjectKey(order[i]),
                  title: Text(label(order[i])),
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return order;
}
