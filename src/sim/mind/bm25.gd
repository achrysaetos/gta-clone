class_name Bm25
## Okapi BM25 over short documents (a macro's about line and triggers), for
## the ROUTE shortlist once the catalog outgrows one enum.

const K1 := 1.2
const B := 0.75


## The ids of the k documents that best match the query, best first. Ties
## keep the documents' order.
static func rank(query: String, docs: Dictionary, k: int) -> Array[StringName]:
	var toks := {}
	var total := 0
	for id in docs:
		toks[id] = tokens(docs[id])
		total += toks[id].size()
	var avg := float(total) / maxf(docs.size(), 1)
	var df := {}
	for id in toks:
		var seen := {}
		for t in toks[id]:
			if not seen.has(t):
				seen[t] = true
				df[t] = df.get(t, 0) + 1
	var scored := []
	var i := 0
	for id in docs:
		var tf := {}
		for t in toks[id]:
			tf[t] = tf.get(t, 0) + 1
		var s := 0.0
		for q in tokens(query):
			if not tf.has(q):
				continue
			var idf := log(1.0 + (docs.size() - df[q] + 0.5) / (df[q] + 0.5))
			s += idf * tf[q] * (K1 + 1.0) / (tf[q] + K1 * (1.0 - B + B * toks[id].size() / avg))
		scored.append([s, i, StringName(id)])
		i += 1
	scored.sort_custom(func(a, b): return a[0] > b[0] or a[0] == b[0] and a[1] < b[1])
	var out: Array[StringName] = []
	for x in scored.slice(0, k):
		out.append(x[2])
	return out


const STOP := ["a", "an", "the", "to", "of", "and", "or", "in", "on", "at", "for", "with", "my", "your", "it", "is", "that", "someone", "something", "i"]


static func tokens(text: String) -> Array:
	var out := []
	for w in Linker.words_of(text.replace("{", " ").replace("}", " ").replace("_", " ")):
		if not w in STOP and w.length() > 1:
			out.append(_stem(w))
	return out


## A crude suffix strip so "letters" meets "letter" and "writing" meets "write".
static func _stem(w: String) -> String:
	for suf in ["ing", "ers", "er", "es", "ed", "s"]:
		if w.length() > suf.length() + 3 and w.ends_with(suf):
			return w.left(w.length() - suf.length())
	return w
