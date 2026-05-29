from __future__ import annotations

import sys

import click
from rich.console import Console
from rich.prompt import Prompt

from djovai import __version__
from djovai.agent import Agent
from djovai.config import load as load_config

console = Console()

BANNER = """[bold cyan]
  ██████╗      ██╗ ██████╗ ██╗   ██╗ █████╗ ██╗
  ██╔══██╗     ██║██╔═══██╗██║   ██║██╔══██╗██║
  ██║  ██║     ██║██║   ██║██║   ██║███████║██║
  ██║  ██║██   ██║██║   ██║╚██╗ ██╔╝██╔══██║██║
  ██████╔╝╚█████╔╝╚██████╔╝ ╚████╔╝ ██║  ██║██║
  ╚═════╝  ╚════╝  ╚═════╝   ╚═══╝  ╚═╝  ╚═╝╚═╝
[/bold cyan][dim]  Super Agent[/dim]
"""


@click.group(invoke_without_command=True)
@click.version_option(__version__, "--version", "-V")
@click.pass_context
def cli(ctx: click.Context):
    if ctx.invoked_subcommand is None:
        ctx.invoke(chat)


@cli.command()
def chat():
    """Start an interactive chat session."""
    console.print(BANNER)
    cfg = load_config()
    try:
        agent = Agent(cfg)
    except ValueError as e:
        console.print(f"[red]Error:[/red] {e}")
        sys.exit(1)

    console.print("[dim]Type [bold]/exit[/bold] or Ctrl-C to quit.[/dim]\n")
    while True:
        try:
            user_input = Prompt.ask("[bold cyan]you[/bold cyan]")
        except (KeyboardInterrupt, EOFError):
            console.print("\n[dim]Goodbye.[/dim]")
            break
        if user_input.strip().lower() in ("/exit", "/quit", "exit", "quit"):
            console.print("[dim]Goodbye.[/dim]")
            break
        if not user_input.strip():
            continue
        agent.run(user_input)


@cli.command()
@click.argument("task")
def run(task: str):
    """Run a single one-shot task and exit."""
    cfg = load_config()
    try:
        agent = Agent(cfg)
    except ValueError as e:
        console.print(f"[red]Error:[/red] {e}")
        sys.exit(1)
    agent.run(task)


if __name__ == "__main__":
    cli()
