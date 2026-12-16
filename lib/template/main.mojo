# See https://create-framework.org/guide/ to get started.

from create import *


struct MyApp(Program):
    var logo: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.logo = Image.load("assets/logo.png")

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.image(self.logo, (0, 50))
        canvas.font_size(48)
        canvas.text("Create", (0, -100))


def main() raises:
    run[MyApp]("{{name}}")
