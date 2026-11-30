import 'package:believers_palace/core/api_client.dart';
import 'package:believers_palace/services/api_service.dart';
import 'package:believers_palace/services/group_chat_receipts.dart';
import 'package:believers_palace/widgets/group_chat_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReceiptApi extends ApiService {
  _ReceiptApi() : super(ApiClient());

  int peerDelivered = 0;
  int peerRead = 0;
  final requests = <({int delivered, int read})>[];

  @override
  Future<({int delivered, int read})> syncGroupChatReceipts(
    String kind,
    String roomId, {
    required int delivered,
    required int read,
  }) async {
    requests.add((delivered: delivered, read: read));
    return (delivered: peerDelivered, read: peerRead);
  }
}

void main() {
  testWidgets('group ticks advance from sent to delivered to read',
      (tester) async {
    final api = _ReceiptApi();
    final receipts = GroupChatReceipts(api, 'community', 'room', () {});
    addTearDown(receipts.dispose);

    Future<void> showMessage() => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: GroupChatBubble(
              content: 'Message',
              authorName: 'Sender',
              mine: true,
              timeLabel: '12:00',
              receipt: receipts.forMessage(4),
            ),
          ),
        ));

    await showMessage();
    expect(find.byIcon(Icons.check), findsOneWidget);
    api.peerDelivered = 4;
    receipts.refresh(4);
    await tester.pump(const Duration(milliseconds: 150));
    expect(api.requests.single, (delivered: 4, read: 0));
    await showMessage();
    expect(find.byIcon(Icons.done_all), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.done_all)).semanticLabel,
        'Delivered');

    api.peerRead = 4;
    receipts.markVisible(4);
    await tester.pump(const Duration(milliseconds: 150));
    expect(api.requests.last, (delivered: 4, read: 4));
    await showMessage();
    final tick = tester.widget<Icon>(find.byIcon(Icons.done_all));
    expect(tick.semanticLabel, 'Seen');
    expect(tick.color, Colors.green.shade700);
  });
}
