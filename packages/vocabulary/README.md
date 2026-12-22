# is_xflow_vocabulary

What xflow's iPad app, xflow's relay and xflow's server must agree on. The
iPad depends on it too, so all three read and write the same types.

- `XflowQuestion`: a question about a passage, the one kind of delivery the
  relay takes. It holds the margin thread's `ConversationId`, the
  `QuestionId` (the same on every retry), what was `asked`, the `Passage`
  (xflow's text anchor: start and end `DocumentPoint`s, the words, and up to
  32 code units either side), the `BookOfQuestion`, and the section the
  passage sits in. The conversation's first question gives the section whole
  (`SectionGiven`); every later one names it by sha256 (`SectionNamed`), so
  its text reaches the model once.
- `AnswerEvent`: what reaches xflow's server for a conversation, and what the
  server hands the iPad, in the same JSON. `PieceStreamed`,
  `StreamRetracted` and `StreamEnded` make up one model call's stream, each
  at a `StreamPosition` (is_conversation_vocabulary's: its call and its
  number from 0, filled in by the flight director). They are a preview.
  `AnswerPosted` is the agent's post, and replaces any preview.
- `XflowPostShape`: the four shapes, as data Nick signs off, one for each
  kind of `AnswerEvent`. Each is one POST to xflow's server at
  `conversations/<conversation>/events`, its body naming its kind as a
  literal; the conversation is pinned from the relay's admission
  (`xflowPostEndpoint`). An answer is never split: one request, up to
  100,000 code units.
- `RequestSigning`: how the iPad signs each request with its Secure Enclave
  key, and the headers that carry the signature.

Every `fromJson` is strict: a field it doesn't read is refused, and so is
anything outside its rules, such as a section whose sha256 isn't its text's.

It is part of
[xflow_connector](https://github.com/intersyntactic/xflow_connector).
