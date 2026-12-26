# is_xflow_relay

xflow's relay, on [is_relay](https://pub.dev/packages/is_relay): the public
entry point for what xflow's iPad app sends, a margin message or a close.

## What a source must supply

- **Its check**, `XflowDeliveryCheck`, on is_xflow_signed_request_check's
  `SignedRequestCheck`: an enrolled device's key, a timestamp within five
  minutes of the box's clock, and an ECDSA P-256 signature over the
  request, refused with 401 before the body is read when the headers are
  missing or wrong. A signed body it can't read as a `ReaderDelivery` (a
  `MarginMessage` or a `CloseRequest`, by its `kind`) is refused with 400.
- **A projection, not the body.** The translator sees only what is
  recorded, and must name the device that signed, so the check records
  `XflowProjection`: the delivery, and the id of the key it verified.
- **Its translator**, `XflowDeliveryTranslator`. A message becomes a
  `MessageSaid` in the conversation `xflow:<conversation>`, inside
  `xflow:<document>`, said by `xflow:<device key id>`, its key
  `message:<id>` so a retry is decided once, and its posts going to
  `xflowPostEndpoint(conversation)`. Its text is the document's title, the
  section whole when the message gives it (a conversation's first), the
  passage with the words either side, and what the reader wrote.

  A close becomes a `PersonAskedToCloseTrajectory` at the same two
  addresses, naming the trajectory the `Posted` event carried and the
  post the reader pressed on, its key `close:<trajectory>` so pressing
  twice is decided once. The trajectory is only the iPad's claim: the
  docking station closes it only while it is the one open there. The next
  message in that conversation starts a new trajectory, which sees nothing
  of the closed one.

## Running it

`bin/xflow_relay.dart`'s doc comment names its settings. `XFLOW_DEVICES`
is a JSON file of enrolled public keys:

```json
{"devices": ["BHn1ABjj…"]}
```

Each is the base64 of a P-256 key's X9.63 form, as CryptoKit's
`x963Representation` gives it. Enrol one by adding it and restarting.

The relay's user needs one sender-table line: it writes `xflow-event`.
