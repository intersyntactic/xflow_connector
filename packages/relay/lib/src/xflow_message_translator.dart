import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;
import 'package:is_relayed_event_vocabulary/is_relayed_event_vocabulary.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';

/// What the relay records of a margin message: the message, and the key the
/// check verified it with. Versioned, so a later form is never read as this
/// one.
final class XflowProjection {
  const XflowProjection({required this.device, required this.message});

  static const _version = 1;

  factory XflowProjection.fromJson(JsonObject json) => json.strictly((r) {
    if (r.integer('projection') != _version) {
      throw JsonFieldException.at(
        r.path.named('projection'),
        const WantedPhrase('projection 1'),
      );
    }
    return XflowProjection(
      device: r.parsed(
        'device',
        DeviceKeyId.parse,
        const WantedPhrase('a device key id'),
      ),
      message: r.decoded('message', MarginMessage.fromJson),
    );
  });

  final DeviceKeyId device;
  final MarginMessage message;

  JsonObject toJson() => .of({
    'projection': _version,
    'device': device.hex,
    'message': message.toJson(),
  });
}

/// Translates what xflow's relay recorded into something said to the agent:
/// the message, with the section given whole on a conversation's first
/// message, rendered as text the model reads.
final class XflowMessageTranslator implements TranslatesRelayedEvents {
  const XflowMessageTranslator();

  @override
  RelayedEventSource get source => RelayedEventSource.parse('xflow')!;

  @override
  Translations translate(RelayedEvent event) {
    final XflowProjection projection;
    try {
      projection = XflowProjection.fromJson(
        JsonObject.decode(utf8.decode(event.bytes)),
      );
    } on FormatException catch (_) {
      // JsonFieldException is a FormatException too.
      return Translations.of([const Unreadable()])!;
    }
    final m = projection.message;
    return Translations.of([
      Translated(
        MessageSaid(
          addressInExternalSystem: AddressInExternalSystem.parse(
            'xflow:${m.conversation.value}',
          )!, // a UUID after a platform name is an address
          containingAddress: AddressInExternalSystem.parse(
            'xflow:${m.book.document.value}',
          )!, // a document id after a platform name is an address
          addressedTo: null,
          postEndpoint: xflowPostEndpoint(m.conversation),
          key: EventKey.parse('message:${m.id.value}')!, // printable
          node: UserSaid(
            author: ActorId.parse('xflow:${projection.device.hex}')!, // hex
            source: SourceMessageId.parse(m.id.value)!, // a UUID
            text: ReceivedText.withBadCharactersReplaced(renderMessage(m)),
          ),
          conversationKind: ConversationKind.oneToOne,
          forTheAgent: WhetherForTheAgent.everyMessageHereIsForTheAgent,
          byAPerson: WhetherSaidByAPerson.saidByAPerson,
        ),
      ),
    ])!; // one item
  }
}

/// [m] as the text the model reads: the book, the section when this
/// message gives it, the passage with the words either side, and what the
/// reader wrote. A conversation's first message carries the section, so it
/// sits early in the model's history, the same bytes on every later call.
String renderMessage(MarginMessage m) {
  final out = StringBuffer()..writeln('Book: ${m.book.title}');
  if (m.section case SectionGiven(:final heading, :final text)) {
    out
      ..writeln('Section: ${heading?.text ?? '(before any heading)'}')
      ..writeln('<section>')
      ..writeln(text)
      ..writeln('</section>');
  }
  final p = m.passage;
  out
    ..writeln('Passage: <passage>${p.exact}</passage>')
    ..writeln('In context: …${p.prefix}[${p.exact}]${p.suffix}…')
    ..write(
      m.text.isEmpty
          ? 'The reader wrote nothing; tell them about this passage.'
          : 'The reader wrote: ${m.text}',
    );
  return out.toString();
}
