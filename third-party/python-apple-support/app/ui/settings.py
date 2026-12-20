"""Platform-neutral equivalents of exteraGram ui.settings dataclasses.

The iOS host can render these descriptors natively. Android View/Java Custom
objects are intentionally not accepted because they cannot run on iOS.
"""
from dataclasses import dataclass, field
from typing import Any, Callable, Optional


@dataclass
class Header:
    text: str


@dataclass
class Divider:
    text: Optional[str] = None


@dataclass
class Switch:
    key: str
    text: str
    default: bool = False
    subtext: Optional[str] = None
    icon: Optional[str] = None
    on_change: Optional[Callable] = None
    on_long_click: Optional[Callable] = None
    link_alias: Optional[str] = None


@dataclass
class Selector:
    key: str
    text: str
    default: int = 0
    items: list = field(default_factory=list)
    icon: Optional[str] = None
    on_change: Optional[Callable] = None
    on_long_click: Optional[Callable] = None
    link_alias: Optional[str] = None


@dataclass
class Input:
    key: str
    text: str
    default: str = ""
    subtext: Optional[str] = None
    icon: Optional[str] = None
    on_change: Optional[Callable] = None
    on_long_click: Optional[Callable] = None
    link_alias: Optional[str] = None


@dataclass
class Text:
    text: str
    subtext: Optional[str] = None
    icon: Optional[str] = None
    accent: bool = False
    red: bool = False
    on_click: Optional[Callable] = None
    on_long_click: Optional[Callable] = None
    create_sub_fragment: Optional[Callable] = None
    link_alias: Optional[str] = None


@dataclass
class EditText:
    key: str
    hint: str
    default: str = ""
    multiline: bool = False
    max_length: Optional[int] = None
    mask: Optional[str] = None
    on_change: Optional[Callable] = None


@dataclass
class Custom:
    item: Any = None
    view: Any = None
    factory: Any = None
    factory_args: tuple = ()
    on_click: Optional[Callable] = None
    on_long_click: Optional[Callable] = None
    create_sub_fragment: Optional[Callable] = None
    link_alias: Optional[str] = None


class SimpleSettingFactory:
    def __init__(self, create_view=None, bind_view=None, **options):
        self.create_view = create_view
        self.bind_view = bind_view
        self.options = dict(options)
        self.instance = self

    @property
    def java(self):
        raise NotImplementedError(
            "Android Java custom setting factories cannot be hosted by the iOS UI."
        )

    def release(self):
        return None

    def __call__(self, *args, **kwargs):
        return Custom(factory=self, factory_args=args, **kwargs)
