import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/components/app_default_padding.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/api/prefetch_service.dart';
import 'package:provider/provider.dart';

/// Reusable board game item input widget (username/geeklist entry)
/// Extracted from HomePage.buildBoardGameItemTextField()
class BoardGameItemInputWidget extends StatefulWidget {
  const BoardGameItemInputWidget({super.key});

  @override
  State<BoardGameItemInputWidget> createState() =>
      _BoardGameItemInputWidgetState();
}

class _BoardGameItemInputWidgetState extends State<BoardGameItemInputWidget> {
  final TextEditingController controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: AppDefaultPadding(
        child: Row(
          children: <Widget>[
            Expanded(
              child: SizedBox(
                height: 35,
                child: Consumer<AppModel>(
                  builder: (context, model, child) => TextFormField(
                    enabled:
                        model.items.itemList.length < AppCommon.maxItemsFromBgg,
                    controller: controller,
                    decoration: InputDecoration(
                      hintText:
                          model.items.itemList.length <
                              AppCommon.maxItemsFromBgg
                          ? AppCommon.itemHintTextMessage
                          : AppCommon.maxItemsMessage,
                    ),
                  ),
                ),
              ),
            ),
            Consumer<AppModel>(
              builder: (context, model, child) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ElevatedButton(
                  child: const Text('Add'),
                  onPressed: () {
                    if (controller.text.isEmpty) return;
                    Item item = Item(controller.text.trim());
                    model.addItem(item);
                    context.analytics.sourceAdded(item.itemType.name);
                    controller.text = '';
                    PrefetchService.warmCache(item);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
