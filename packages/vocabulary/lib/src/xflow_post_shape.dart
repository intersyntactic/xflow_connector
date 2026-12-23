import 'package:checked_json/checked_json.dart' show JsonObject, JsonValue;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show PinName, PlatformName, PostEndpoint, PostShape;
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show CreationReadingRule, JsonFieldName, JsonKey, JsonPath, RefusingStatus;

import 'xflow_ids.dart';

/// xflow, as a platform is named in addresses, endpoints and shapes.
final xflowPlatform = PlatformName.parse('xflow')!;

/// The pin naming a post's conversation: the iPad's margin thread.
final xflowConversationPin = PinName.parse('conversation')!;

/// Where posts and streamed pieces for [conversation] go.
PostEndpoint xflowPostEndpoint(ConversationId conversation) => PostEndpoint.of(
  xflowPlatform,
  {xflowConversationPin: conversation.value},
)!; // a conversation id is never empty and JSON carries it

/// Where xflow's server takes what the web request driver sends. Every
/// shape posts to `<this>conversations/<conversation>/events`.
const xflowServerBase = 'https://xflow.intersyntactic.space/xflow/';

/// The most UTF-16 code units one streamed piece carries. A piece is about
/// a sentence, or a second of text.
const xflowMaxPieceLength = 4000;

/// The most UTF-16 code units a whole post carries. A post goes as one
/// request, never split, since each one the server takes replaces the
/// margin's text.
const xflowMaxPostLength = 100000;

/// xflow's shapes, one for each kind of `ConversationEvent`. Each is one request
/// to the same address, its body naming its kind as a literal, so the
/// server reads it as `ConversationEvent.fromJson` does.
enum XflowPostShape {
  /// More text of a model call's reply, at its stream position.
  piece,

  /// A model call's text so far withdrawn, at its stream position.
  retraction,

  /// A model call's stream over, at its stream position.
  end,

  /// The agent's post, as one request.
  posted;

  /// This shape as JSON, the data Nick signs off.
  JsonObject get json => JsonObject.of({
    'platform': xflowPlatform.value,
    'address': {
      'base': {'literal': xflowServerBase},
      'segments': [
        {'literal': 'conversations'},
        {'pinned': xflowConversationPin.value},
        {'literal': 'events'},
      ],
    },
    'escapeTables': {'plain': <String, String>{}},
    'templates': {'event': _template},
    'body': 'event',
    'maxRequestsPerPost': 1,
    'response': _readingRule.toJson(),
  });

  Map<String, Object?> get _template => {
    'object': {
      'kind': {'literal': name},
      if (this != posted) 'position': {'streamPosition': <String, Object?>{}},
      if (this == posted) 'trajectory': {'trajectory': <String, Object?>{}},
      if (this == piece || this == posted)
        'text': {
          'text': {
            'escape': 'plain',
            'maxLength': this == piece
                ? xflowMaxPieceLength
                : xflowMaxPostLength,
            'nonEmpty': true,
          },
        },
    },
  };

  /// This shape, read from [json] as the flight director reads it.
  PostShape get shape => _shapes[index];

  static final _shapes = [
    for (final s in values) PostShape.fromJson(JsonValue.parse(s.json)),
  ];

  /// The xflow shape [shape] is; null when it is none of them.
  static XflowPostShape? of(PostShape shape) {
    for (final s in values) {
      if (s.shape == shape) return s;
    }
    return null;
  }
}

/// How the server's response is read: a 429 took nothing; a 201 with `id`
/// took the event it names, its number in the conversation, which the iPad
/// resumes from; any other response may have taken it.
final _readingRule = CreationReadingRule.of(
  refusingStatuses: [RefusingStatus.parse(429)!],
  createdAt: JsonPath([JsonKey(JsonFieldName.parse('id')!)]),
)!; // one field, which one set of kept fields holds
