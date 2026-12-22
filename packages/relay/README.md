# is_xflow_relay

xflow's relay, on [is_relay](https://pub.dev/packages/is_relay): the public
entry point for questions from xflow's iPad app.

## What a source must supply

- **Its check**, `XflowDeliveryCheck`. The headers name an enrolled
  device's key (`X-Xflow-Device`), a timestamp within five minutes of the
  box's clock (`X-Xflow-Timestamp`), and an ECDSA P-256 signature
  (`X-Xflow-Signature`), refused with 401 before the body is read when any
  is missing or wrong. The body's check verifies the signature over
  is_xflow_vocabulary's `RequestSigning.textToSign`, then reads the body as
  an `XflowQuestion`, refusing one it can't read with 400. The box holds
  only the devices' public keys, so nothing here can sign.
- **A projection, not the body.** The translator sees only what is
  recorded, and must name the device that signed, so the check records
  `XflowProjection`: the question, and the id of the key it verified.
- **Its translator**, `XflowQuestionTranslator`. A question becomes a
  `MessageSaid` in the conversation `xflow:<conversation>`, inside
  `xflow:<document>`, said by `xflow:<device key id>`, its key
  `question:<question>` so a retry is decided once, and its posts going to
  `xflowPostEndpoint(conversation)`. Its text is the book's title, the
  section whole when the question gives it (a conversation's first), the
  passage with the words either side, and what was asked.

## Running it

`bin/xflow_relay.dart`'s doc comment names its settings. `XFLOW_DEVICES`
is a JSON file of enrolled public keys:

```json
{"devices": ["BHn1ABjj…"]}
```

Each is the base64 of a P-256 key's X9.63 form, as CryptoKit's
`x963Representation` gives it. Enrol one by adding it and restarting.

The relay's user needs one sender-table line: it writes `xflow-event`.
