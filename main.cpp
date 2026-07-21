#include <iostream>
#include <cstdlib>

#include <fmt/core.h>
#include <fmt/format.h>

using namespace std;

int main(void) {
  auto a = 1;
  auto b = 2;
  cout << a + b << endl;
  fmt::print("fmt: {} + {} = {}\n", a, b, a + b);
  return 0;
}