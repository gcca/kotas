import pytest

from _urlshortener import shorten_url


@pytest.mark.parametrize(
    "url",
    [
        "http://demo.comhttps://example.com:8443/path?q=hello%20world#section",
        "https://例え.テスト/café/🌎",
        pytest.param("http://example.com/" + "a" * 8192, id="long-path"),
    ],
)
def test_shortened_format(url: str):
    shortened = shorten_url(url)

    assert isinstance(shortened, str)

    assert shortened.isascii()
    assert shortened.isalnum()

    assert len(shortened) <= 17


@pytest.mark.parametrize(
    "path_len", [2**i for i in range(10, 21)], ids=lambda n: f"{n // 1024}KiB"
)
def test_length_path(path_len: int):
    shortened = shorten_url("http://example.com/" + "a" * path_len)
    assert len(shortened) <= 17


def test_unequal_paths():
    assert shorten_url("http://example.com/a") != shorten_url(
        "http://example.com/b"
    )


def test_rejects_unpaired():
    with pytest.raises(UnicodeEncodeError):
        shorten_url("http://example.com/\ud800")
