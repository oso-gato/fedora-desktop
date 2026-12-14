"""Small color target for a disposable full-screen Foot terminal."""
import os
import signal
import termios
import tty


def draw(color):
    width, height = os.get_terminal_size()
    block = "".join(f"\033[{row};{width // 2 - 5}H\033[48;5;{color}m            "
                    for row in range(height // 2 - 3, height // 2 + 4))
    os.write(1, (block + "\033[0m").encode())


def resized(*_):
    os.write(1, b"\033[2J")
    draw(current)


previous = termios.tcgetattr(0)
current = 21
try:
    tty.setraw(0)
    os.write(1, b"\033[2J\033[?25l")
    signal.signal(signal.SIGWINCH, resized)
    draw(current)
    while (key := os.read(0, 1)) in (b"r", b"g"):
        current = 196 if key == b"r" else 46
        draw(current)
finally:
    os.write(1, b"\033[0m\033[2J\033[H\033[?25h")
    termios.tcsetattr(0, termios.TCSANOW, previous)
