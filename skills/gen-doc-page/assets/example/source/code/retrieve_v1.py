def retrieve(query, index, k=5):
    vector = embed(query)
    hits = index.search(vector, k)
    return [h.text for h in hits]
