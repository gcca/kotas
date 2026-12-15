def test_s_simple(client):
    res = client.get("/s/https://test.com")
    assert res.status_code == 200
    assert res.data


def test_s_round_trip(client):
    url = "https://example.org/path"
    shortened = client.get(f"/s/{url}")

    assert shortened.status_code == 200
    code = shortened.get_data(as_text=True)
    
    repeated = client.get(f"/s/{url}")
    assert repeated.status_code == 200
    
    assert repeated.get_data(as_text=True) == code

    restored = client.get(f"/u/{code}")
    assert restored.status_code == 200
    assert restored.get_data(as_text=True) == url


def test_with_query_params(client):
    url = "http://example.com?param=value&other=extra"
    
    s_res = client.get(f"/s/{url}")
    assert s_res.status_code == 200

    code = s_res.get_data(as_text=True)
    assert len(code) <= 17
    
    u_res = client.get(f"/u/{code}")
    assert u_res.status_code == 200

    u_url = u_res.get_data(as_text=True)
    assert u_url == url


def test_preserves_encoded_path_and_query(client):
    base = "https://example.org/a%2Fb"
    urls = [base, base + "?tag=a+b&tag=c%20d&empty=&next=%2Ffoo%3Fx%3D1"]
    for url in urls:
        response = client.get(f"/s/{url}")
        assert response.status_code == 200
        code = response.get_data(as_text=True)
        assert client.get(f"/u/{code}").get_data(as_text=True) == url
