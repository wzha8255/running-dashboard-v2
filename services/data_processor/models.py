import base64
import json

from pydantic import BaseModel


class PubSubMessage(BaseModel):
    data: str
    messageId: str
    publishTime: str


class PubSubEnvelope(BaseModel):
    """
    Shape of a Pub/Sub push delivery to a Cloud Run endpoint.
    https://cloud.google.com/pubsub/docs/push#receive_push
    """
    message: PubSubMessage
    subscription: str

    def decode_data(self) -> dict:
        """Base64-decode and JSON-parse the message payload."""
        raw = base64.b64decode(self.message.data).decode("utf-8")
        return json.loads(raw)
