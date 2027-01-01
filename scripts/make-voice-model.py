#!/usr/bin/env python3
"""Makes the model the hub fetches for its voice: make-voice-model.py <kokoro-v1.0.onnx> <folder>

Kokoro's own file keeps each weight in 32 bits. Here they are kept in 16, and a step in front of each turns it back while the model is loaded,
so what computes is the same as before and the file is half as large. Both files are held against a SHA-256.

Needs numpy and protobuf. Run it with `python3 -I`, by the Python that scripts/voice-parts.sh takes its parts from. Nothing is fetched.
"""
import hashlib
import sys
from pathlib import Path

import numpy as np
from google.protobuf import descriptor_pb2, descriptor_pool, message_factory

NAME = "kokoro-v1.0-half.onnx"
ORIGINAL = "7d5df8ecf7d4b1878015a32686053fd0eebe2bc377234608764cc0ef3636a6c5"
RESULT = "70857d9646498bd2886f6cd055bf08c3be001ce8b2af59f073f77b6692f2a34c"  # also in Sources/VoiceModel/ModelFile.swift
FEWEST = 4096  # a smaller table is not worth a step of its own
FLOAT, HALF = 1, 10  # as ONNX numbers its types
ATTRIBUTE_IS_INT = 2

_Field = descriptor_pb2.FieldDescriptorProto
_INT64, _INT32, _STRING, _BYTES = _Field.TYPE_INT64, _Field.TYPE_INT32, _Field.TYPE_STRING, _Field.TYPE_BYTES
# The few messages of ONNX that matter here, as (name, number, type, is a list). Every other field is kept as it came, but behind these.
_MESSAGES = {
    "Tensor": [("dims", 1, _INT64, True), ("data_type", 2, _INT32, False), ("name", 8, _STRING, False), ("raw_data", 9, _BYTES, False)],
    "Attribute": [("name", 1, _STRING, False), ("i", 3, _INT64, False), ("t", 5, "Tensor", False), ("type", 20, _INT32, False)],
    "Node": [("input", 1, _STRING, True), ("output", 2, _STRING, True), ("name", 3, _STRING, False), ("op_type", 4, _STRING, False),
             ("attribute", 5, "Attribute", True), ("domain", 7, _STRING, False)],
    "Graph": [("node", 1, "Node", True), ("name", 2, _STRING, False), ("initializer", 5, "Tensor", True)],
    "OperatorSet": [("domain", 1, _STRING, False), ("version", 2, _INT64, False)],
    "Model": [("ir_version", 1, _INT64, False), ("graph", 7, "Graph", False), ("opset_import", 8, "OperatorSet", True)],
}


def onnx_messages():
    file = descriptor_pb2.FileDescriptorProto(name="onnx-part.proto", package="onnx", syntax="proto2")
    for name, fields in _MESSAGES.items():
        message = file.message_type.add(name=name)
        for field, number, kind, is_list in fields:
            made = message.field.add(name=field, number=number, label=_Field.LABEL_REPEATED if is_list else _Field.LABEL_OPTIONAL)
            if isinstance(kind, str):
                made.type, made.type_name = _Field.TYPE_MESSAGE, f".onnx.{kind}"
            else:
                made.type = kind
    pool = descriptor_pool.DescriptorPool()
    pool.Add(file)
    return {name: message_factory.GetMessageClass(pool.FindMessageTypeByName(f"onnx.{name}")) for name in _MESSAGES}


def halved(original: bytes) -> bytes:
    messages = onnx_messages()
    model = messages["Model"]()
    model.ParseFromString(original)
    tables, steps = [], []
    for table in model.graph.initializer:
        if table.data_type != FLOAT or len(table.raw_data) < FEWEST * 4:
            tables.append(table)
            continue
        half = messages["Tensor"](name=f"{table.name}.h", data_type=HALF, raw_data=np.frombuffer(table.raw_data, np.float32).astype(np.float16).tobytes())
        half.dims.extend(table.dims)
        tables.append(half)
        step = messages["Node"](op_type="Cast", name=f"{table.name}/Cast", input=[half.name], output=[table.name])
        step.attribute.add(name="to", type=ATTRIBUTE_IS_INT, i=FLOAT)
        steps.append(step)
    nodes = list(model.graph.node)
    del model.graph.node[:], model.graph.initializer[:]
    model.graph.node.extend(steps + nodes)
    model.graph.initializer.extend(tables)
    return model.SerializeToString(deterministic=True)


def check(what: str, data: bytes, digest: str) -> None:
    got = hashlib.sha256(data).hexdigest()
    if got != digest:
        sys.exit(f"{what} is not the one it should be: {got}")


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit("make-voice-model.py <kokoro-v1.0.onnx> <folder>")
    original = Path(sys.argv[1]).read_bytes()
    check("the original", original, ORIGINAL)
    model = halved(original)
    check("the result", model, RESULT)
    place = Path(sys.argv[2]) / NAME
    place.write_bytes(model)
    print(f"{place}\n{len(model)} bytes")


if __name__ == "__main__":
    main()
