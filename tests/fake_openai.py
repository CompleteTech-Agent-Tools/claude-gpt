"""A minimal stand-in for the OpenAI Responses API: asks for one Bash call, then answers with its output."""

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        outputs = [i["output"] for i in body.get("input", []) if i.get("type") == "function_call_output"]
        tools = [t.get("name") for t in body.get("tools", [])]
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.end_headers()
        self.sequence = 0

        response = {"id": "resp_1", "object": "response", "created_at": 1, "model": body["model"],
                    "status": "in_progress", "output": []}
        self.event("response.created", response=response)
        item = self.tool_call() if "Bash" in tools and not outputs else self.message(outputs, body)
        response.update(status="completed", output=[item],
                        usage={"input_tokens": 10, "output_tokens": 5, "total_tokens": 15})
        self.event("response.completed", response=response)

    def event(self, kind, **data):
        data.update(type=kind, sequence_number=self.sequence)
        self.sequence += 1
        self.wfile.write(f"event: {kind}\ndata: {json.dumps(data)}\n\n".encode())

    def tool_call(self):
        arguments = json.dumps({"command": "echo hello-from-tool", "description": "test"})
        item = {"id": "fc_1", "type": "function_call", "call_id": "call_1", "name": "Bash",
                "arguments": "", "status": "in_progress"}
        self.event("response.output_item.added", output_index=0, item=item)
        self.event("response.function_call_arguments.delta", item_id="fc_1", output_index=0, delta=arguments)
        self.event("response.function_call_arguments.done", item_id="fc_1", output_index=0, arguments=arguments)
        item = {**item, "arguments": arguments, "status": "completed"}
        self.event("response.output_item.done", output_index=0, item=item)
        return item

    def message(self, outputs, body):
        # With tools disabled, report exactly what reached the Responses endpoint.
        if outputs:
            text = f"tool said: {outputs[-1]}"
        else:
            text = f"received {body['model']} {body.get('service_tier', 'standard')}"
        where = {"item_id": "msg_1", "output_index": 0, "content_index": 0}
        item = {"id": "msg_1", "type": "message", "role": "assistant", "status": "in_progress", "content": []}
        self.event("response.output_item.added", output_index=0, item=item)
        self.event("response.content_part.added", **where, part={"type": "output_text", "text": "", "annotations": []})
        self.event("response.output_text.delta", **where, delta=text)
        self.event("response.output_text.done", **where, text=text)
        item = {**item, "status": "completed", "content": [{"type": "output_text", "text": text, "annotations": []}]}
        self.event("response.output_item.done", output_index=0, item=item)
        return item


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w") as port_file:
    port_file.write(str(server.server_port))
server.serve_forever()
