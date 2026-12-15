#include <Python.h>

#include <time.h>

static constexpr const char ALPHABET[] =
    "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
static constexpr int BASE = sizeof ALPHABET - 1;

static inline uint64_t hash(const char *s, Py_ssize_t len) {
  uint64_t h = 0xcbf29ce484222325ULL;
  for (Py_ssize_t i = 0; i < len; i++) {
    h ^= (uint8_t)s[i];
    h *= 0x100000001b3ULL;
  }
  return h;
}

static inline int baseAB(char *buf, int i, uint64_t n) {
  do {
    buf[--i] = ALPHABET[n % sizeof BASE];
    n /= BASE;
  } while (n);
  return i;
}

static PyObject *shorten_url(PyObject *, PyObject *arg) {
  if (!PyUnicode_Check(arg)) {
    PyErr_Format(PyExc_TypeError, "expected str, got %T", arg);
    return nullptr;
  }

  Py_ssize_t len;
  const char *url = PyUnicode_AsUTF8AndSize(arg, &len);
  if (!url)
    return nullptr;

  uint64_t n = (uint64_t)time(nullptr);
  uint64_t h = hash(url, len) & 0xFFFFFFFF;

  char buf[17];
  int i = sizeof buf;
  i = baseAB(buf, i, h);
  i = baseAB(buf, i, n);

  return PyUnicode_FromStringAndSize(buf + i, sizeof buf - i);
}

static PyMethodDef methods[] = {
    {"shorten_url", shorten_url, METH_O, "Shorten a URL."},
    {nullptr, nullptr, 0, nullptr},
};

static PyModuleDef module = {
    PyModuleDef_HEAD_INIT, "_urlshortener", nullptr, -1, methods,
};

PyMODINIT_FUNC PyInit__urlshortener(void) { return PyModule_Create(&module); }
