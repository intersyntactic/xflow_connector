## 0.1.0

- First release: `SignedRequestCheck`, the check that a request came from
  one of xflow's enrolled iPads (an enrolled key, a timestamp within five
  minutes, an ECDSA P-256 signature over the method, path and body), with
  `EnrolledDevices`, `DevicePublicKey` and the closed `SignedRequestRefusal`.
