# How to Use

1. Open the target website and run the following in the browser Developer Console:

```javascript
[...new Set(
    performance.getEntriesByType("resource")
        .map(r => new URL(r.name).hostname)
)].sort()
```

2. Save the output to `domains.txt`.

3. Run:

```bash
cat domains.txt | ./check_fakeip.sh
```