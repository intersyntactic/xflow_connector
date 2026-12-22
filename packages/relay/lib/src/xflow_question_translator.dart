import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;
import 'package:is_relayed_event_vocabulary/is_relayed_event_vocabulary.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';

/// What the relay records of a question: the question, and the key the
/// check verified it with. Versioned, so a later form is never read as this
/// one.
final class XflowProjection {
  const XflowProjection({required this.device, required this.question});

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
      question: r.decoded('question', XflowQuestion.fromJson),
    );
  });

  final DeviceKeyId device;
  final XflowQuestion question;

  JsonObject toJson() => .of({
    'projection': _version,
    'device': device.hex,
    'question': question.toJson(),
  });
}

/// Translates what xflow's relay recorded into something said to the agent:
/// the question, with the section given whole on a conversation's first
/// question, rendered as text the model reads.
final class XflowQuestionTranslator implements TranslatesRelayedEvents {
  const XflowQuestionTranslator();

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
    final q = projection.question;
    return Translations.of([
      Translated(
        MessageSaid(
          addressInExternalSystem: AddressInExternalSystem.parse(
            'xflow:${q.conversation.value}',
          )!, // a UUID after a platform name is an address
          containingAddress: AddressInExternalSystem.parse(
            'xflow:${q.book.document.value}',
          )!, // a document id after a platform name is an address
          addressedTo: null,
          postEndpoint: xflowPostEndpoint(q.conversation),
          key: EventKey.parse('question:${q.question.value}')!, // printable
          node: UserSaid(
            author: ActorId.parse('xflow:${projection.device.hex}')!, // hex
            source: SourceMessageId.parse(q.question.value)!, // a UUID
            text: ReceivedText.withBadCharactersReplaced(renderQuestion(q)),
          ),
          conversationKind: ConversationKind.oneToOne,
          forTheAgent: WhetherForTheAgent.everyMessageHereIsForTheAgent,
          byAPerson: WhetherSaidByAPerson.saidByAPerson,
        ),
      ),
    ])!; // one item
  }
}

/// [q] as the text the model reads: the book, the section when this
/// question gives it, the passage with the words either side, and what was
/// asked. A conversation's first question carries the section, so it sits
/// early in the model's history, the same bytes on every later call.
String renderQuestion(XflowQuestion q) {
  final out = StringBuffer()..writeln('Book: ${q.book.title}');
  if (q.section case SectionGiven(:final heading, :final text)) {
    out
      ..writeln('Section: ${heading?.text ?? '(before any heading)'}')
      ..writeln('<section>')
      ..writeln(text)
      ..writeln('</section>');
  }
  final p = q.passage;
  out
    ..writeln('Passage: <passage>${p.exact}</passage>')
    ..writeln('In context: …${p.prefix}[${p.exact}]${p.suffix}…')
    ..write(
      q.asked.isEmpty
          ? 'Question: (none; tell me about this passage)'
          : 'Question: ${q.asked}',
    );
  return out.toString();
}
