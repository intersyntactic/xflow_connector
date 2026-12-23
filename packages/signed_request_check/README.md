# is_xflow_signed_request_check

The check that a request to the box came from one of xflow's enrolled
iPads. xflow's relay runs it on each message or close the iPad posts, and xflow's
server on each conversation stream the iPad opens. is_xflow_vocabulary's
`RequestSigning` describes the wire; this package judges a request by it.

`SignedRequestCheck` takes the `EnrolledDevices` and checks, in order:

1. the `X-Xflow-Device` header names an enrolled key;
2. `X-Xflow-Timestamp` is within five minutes of now, either way;
3. `X-Xflow-Signature` is 64 base64 bytes, an ECDSA P-256 signature over
   `RequestSigning.textToSign` rebuilt from the method, path and body that
   actually arrived. The path is signed, so a signature that opens one
   conversation's stream can't open another's.

`checkHeaders` runs the first two and the signature's form before a body is
read; `HeadersFromEnrolledKey.checkBody` verifies it. `check` runs both for
a request already whole, such as a GET. A refusal is a
`SignedRequestRefusal`, whose `why` is fit for a log.

`EnrolledDevices.fromJson` reads `{"devices": ["<base64 X9.63 key>", …]}`
and refuses a key that isn't a point on P-256, which pointycastle doesn't
check. The box holds only public keys, so nothing here can sign.

Within the five minutes, the same signed request is accepted twice; only
TLS keeps it from being captured to resend.
