def retrieve(query, index, k=5, min_score=0.3):
    vector = embed(query)
    hits = index.search(vector, k * 2)
    hits = [h for h in hits if h.score >= min_score]
    return [h.text for h in rerank(query, hits)[:k]]
