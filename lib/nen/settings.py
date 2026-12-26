# nen.toml. An unknown name is refused: a misspelt setting would otherwise be silently ignored.
import re
import tomllib
from dataclasses import dataclass

from . import CouldNot

UNITS = {"s": 1, "m": 60, "h": 3600}


@dataclass
class Settings:
    prepare: str = ""
    limit: float = 600.0


def load(root):
    try:
        return parse((root / "nen.toml").read_text(encoding="utf-8"))
    except FileNotFoundError:
        return Settings()
    except (OSError, UnicodeDecodeError) as error:
        raise CouldNot(f"nen.toml cannot be read: {error}")


def parse(text):
    try:
        found = tomllib.loads(text)
    except tomllib.TOMLDecodeError as error:
        raise CouldNot(f"nen.toml cannot be read: {error}")
    unknown = sorted(set(found) - {"prepare", "limit"})
    if unknown:
        raise CouldNot(f"nen.toml has a setting nen does not know: {', '.join(unknown)}")
    if not isinstance(found.get("prepare", ""), str):
        raise CouldNot("nen.toml: prepare is one command, in quotes")
    limit = re.fullmatch(r"(\d+)([smh])", str(found.get("limit", "10m")))
    if not limit or not int(limit[1]):
        raise CouldNot('nen.toml: limit is a duration such as "90s", "10m" or "1h"')
    return Settings(found.get("prepare", ""), float(int(limit[1]) * UNITS[limit[2]]))
