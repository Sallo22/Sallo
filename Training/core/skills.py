"""Training records and extension points for new source materials."""

from dataclasses import dataclass, field
from typing import Protocol


@dataclass(frozen=True)
class Material:
    kind: str
    content: str
    start_seconds: float | None = None
    end_seconds: float | None = None
    options: dict = field(default_factory=dict)

    def __post_init__(self):
        if self.start_seconds is not None and self.start_seconds < 0:
            raise ValueError("Начало фрагмента должно быть неотрицательным.")
        if self.end_seconds is not None and self.end_seconds <= (self.start_seconds or 0):
            raise ValueError("Конец фрагмента должен быть позже начала.")


class MaterialTool(Protocol):
    def extract(self, material: Material) -> str:
        """Turn the selected source into text features usable by a skill."""
        ...


class TextTool:
    def extract(self, material):
        return material.content


@dataclass
class Example:
    skill: str
    task: str
    material: Material | None
    desired_result: str
    correction: str = ""
    previous_result: str = ""
    original_question: str = ""
    target: str = ""
    variant: str = "full"
    extracted_material: str = ""
    id: int = 0

    @property
    def model_input(self):
        return join_input(self.task, self.extracted_material)


def join_input(task, extracted=""):
    return f"{task}\n{extracted}" if extracted else task


class Skills:
    def __init__(self):
        self.names = {"qa", "text"}
        self.tools = {"text": TextTool()}

    def register(self, name):
        self.names.add(name)

    def register_tool(self, kind, tool: MaterialTool):
        self.tools[kind] = tool

    def extract(self, skill, material):
        if skill not in self.names:
            raise ValueError(f"Навык «{skill}» ещё не подключён.")
        if material is None:
            return ""
        if material.kind not in self.tools:
            raise ValueError(f"Для материала «{material.kind}» ещё нет инструмента.")
        return self.tools[material.kind].extract(material)
