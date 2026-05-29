from __future__ import annotations

import subprocess
from typing import Any

import anthropic
from rich.console import Console
from rich.markdown import Markdown

console = Console()

TOOLS: list[dict] = [
    {
        "name": "bash",
        "description": "Run a bash command and return stdout/stderr.",
        "input_schema": {
            "type": "object",
            "properties": {
                "command": {"type": "string", "description": "The shell command to run."}
            },
            "required": ["command"],
        },
    },
]


def _run_tool(name: str, inputs: dict) -> str:
    if name == "bash":
        result = subprocess.run(
            inputs["command"],
            shell=True,
            capture_output=True,
            text=True,
            timeout=60,
        )
        output = result.stdout
        if result.stderr:
            output += f"\n[stderr]\n{result.stderr}"
        return output.strip() or "(no output)"
    return f"Unknown tool: {name}"


class Agent:
    def __init__(self, cfg: dict):
        if not cfg.get("api_key"):
            raise ValueError(
                "ANTHROPIC_API_KEY not set. Edit ~/.djovai/.env or set the env var."
            )
        self.client = anthropic.Anthropic(api_key=cfg["api_key"])
        self.model = cfg["model"]
        self.max_tokens = cfg["max_tokens"]
        self.messages: list[dict[str, Any]] = []
        self.system = (
            "You are djovai, a super agent. You are direct, capable, and use tools freely. "
            "Think step-by-step before acting. When you run bash commands, verify results."
        )

    def run(self, user_input: str) -> str:
        self.messages.append({"role": "user", "content": user_input})

        while True:
            response = self.client.messages.create(
                model=self.model,
                max_tokens=self.max_tokens,
                system=self.system,
                tools=TOOLS,
                messages=self.messages,
            )

            # collect text + tool uses from this response
            tool_uses = []
            text_parts = []
            for block in response.content:
                if block.type == "text":
                    text_parts.append(block.text)
                elif block.type == "tool_use":
                    tool_uses.append(block)

            if text_parts:
                console.print(Markdown("\n".join(text_parts)))

            if response.stop_reason == "end_turn" or not tool_uses:
                self.messages.append({"role": "assistant", "content": response.content})
                return "\n".join(text_parts)

            # execute tools
            self.messages.append({"role": "assistant", "content": response.content})
            tool_results = []
            for tu in tool_uses:
                console.print(f"[dim]  ⚙ {tu.name}({tu.input})[/dim]")
                result = _run_tool(tu.name, tu.input)
                tool_results.append({
                    "type": "tool_result",
                    "tool_use_id": tu.id,
                    "content": result,
                })
            self.messages.append({"role": "user", "content": tool_results})
