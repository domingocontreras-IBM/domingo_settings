import sys
import os
import json


def greet(name: str) -> str:
    # we recieve a name and greet it
    return "hello " + name


count: int = "not an int"
print(os.getcwd(),greet( "a" ))
