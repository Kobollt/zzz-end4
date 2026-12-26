#!/usr/bin/env python3
"""Plain JSON transport for the shell. No credentials, disk cache or audio access."""
import json
import re
import sys
import unicodedata
from urllib.error import HTTPError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen

STAMP = re.compile(r'\[(\d{1,3}):([0-5]?\d(?:[.,]\d+)?)\]')


def parse_lrc(text):
    offset = re.search(r'\[offset:([+-]?\d+)\]', text, re.I)
    correction = int(offset[1]) / 1000 if offset else 0
    lines = []
    for line in text.splitlines():
        tags = list(STAMP.finditer(line))
        if not tags:
            continue
        words = re.sub(r'<\d+:\d+(?:\.\d+)?>', '', line[tags[-1].end():]).strip()
        for tag in tags:
            at = int(tag[1])*60 + float(tag[2].replace(',', '.')) - correction
            lines.append(dict(time=max(0, at), text=words))
    return sorted(lines, key=lambda x: x['time']) if any(x['text'] for x in lines) else []


def norm(text):
    return ' '.join(re.findall(r'\w+', unicodedata.normalize('NFKC', text or '').casefold().replace('ё','е')))


def request(url):
    try:
        req = Request(url, headers={'User-Agent':'ZenlessShell/1.0', 'Accept':'application/json'})
        with urlopen(req, timeout=3.5) as response:
            return json.loads(response.read(1024*1024))
    except HTTPError as exc:
        if exc.code in (400,404):
            return {}
        raise


def lookup(title, artist, duration, get=request):
    title, artist = title.strip(), artist.strip()
    if not title or not artist:
        return {'status':'no_info'}
    params = dict(track_name=title, artist_name=artist)
    exact = dict(params)
    if duration > 0:
        exact['duration'] = round(duration)
    failed = False
    plain = ''
    # Search first: metadata often has multiple recordings of different lengths.
    for path in ('search?'+urlencode(params), 'get?'+urlencode(exact)):
        try:
            response = get('https://lrclib.net/api/'+path)
        except (OSError,ValueError,TimeoutError):
            failed = True
            break
        matches = []
        for entry in response if isinstance(response,list) else [response]:
            if not isinstance(entry,dict):
                continue
            if norm(entry.get('trackName')) != norm(title) or norm(entry.get('artistName')) != norm(artist):
                continue
            try:
                diff = abs(float(entry.get('duration') or duration)-duration) if duration else 0
            except (ValueError,TypeError):
                continue
            if diff <= 6:
                matches.append((diff,entry))
        for _, entry in sorted(matches,key=lambda item:item[0]):
            lines = parse_lrc(entry.get('syncedLyrics') or '')
            if lines:
                return dict(status='ok',source='lrclib',lines=lines)
            plain = plain or (entry.get('plainLyrics') or '').strip()
        if plain:
            return dict(status='plain',source='lrclib',plain=plain)
    try:
        response = get('https://api.lyrics.ovh/v1/'+quote(artist,safe='')+'/'+quote(title,safe=''))
        if isinstance(response,dict) and isinstance(response.get('lyrics'),str):
            plain = response['lyrics'].strip()
            if plain:
                return dict(status='plain',source='lyrics.ovh',plain=plain)
    except (OSError,ValueError,TimeoutError):
        failed = True
    return dict(status='error' if failed else 'not_found')


if __name__ == '__main__':
    try:
        out = lookup(sys.argv[1],sys.argv[2],float(sys.argv[3]))
    except Exception:
        out = dict(status='error')
    print(json.dumps(out,ensure_ascii=True,separators=(',',':')),flush=True)
