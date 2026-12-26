# is_xflow_vocabulary

What xflow's iPad app, xflow's relay and xflow's server must agree on. The
iPad depends on it too, so all three read and write the same types.

- `ReaderDelivery`: what the iPad sends the relay, its `kind` saying which
  of two it is. A `MarginMessage` (`message`) is what the reader writes
  about a passage (a question, a request or a remark). A `CloseRequest`
  (`close`) closes the conversation's trajectory, pressed on a post: it
  names the trajectory the `Posted` event carried and the post's
  `EventNumber`, the number xflow's server gave it. The next message there
  starts a new trajectory, which sees nothing of the closed one.
- A `MarginMessage` holds the margin thread's `ConversationId`, the
  `MessageId` (the same on every retry), its `text`, the `Passage`
  (xflow's text anchor: start and end `DocumentPoint`s, the words, and up to
  32 code units either side), the `MessageDocument`, and the section the
  passage sits in. The conversation's first message gives the section whole
  (`SectionGiven`); every later one names it by sha256 (`SectionNamed`), so
  its text reaches the model once.
- `ConversationEvent`: what reaches xflow's server for a conversation, and what the
  server hands the iPad, in the same JSON. `PieceStreamed`,
  `StreamRetracted` and `StreamEnded` make up one model call's stream, each
  at a `StreamPosition` (is_conversation_vocabulary's: its call and its
  number from 0, filled in by the flight director). They are a preview.
  `Posted` is the agent's post, and replaces any preview. It names the
  trajectory that posted it, which a `CloseRequest` sends back.
- `XflowPostShape`: the four shapes, as data Nick signs off, one for each
  kind of `ConversationEvent`. Each is one POST to xflow's server at
  `conversations/<conversation>/events`, its body naming its kind as a
  literal; the conversation is pinned from the relay's admission
  (`xflowPostEndpoint`). A post is never split: one request, up to
  100,000 code units.
- xflow's ids, and the only place they are made: `DocumentId.ofImport`,
  `SourceId.ofBytes` and `BlockId.forImportedBlock` name what an importer
  makes from a source file's bytes, so every device names it alike;
  `ConversationId.fresh` and `MessageId.fresh` are random v4 UUIDs. A
  `Passage` may be any length; a `MarginMessage` carries one of at most
  20,000 code units.
- `RequestSigning`: how the iPad signs each request with its Secure Enclave
  key, and the headers that carry the signature.

Every `fromJson` is strict: a field it doesn't read is refused, and so is
anything outside its rules, such as a section whose sha256 isn't its text's.

It is part of
[xflow_connector](https://github.com/intersyntactic/xflow_connector).
