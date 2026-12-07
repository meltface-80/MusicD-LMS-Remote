package Plugins::MallardHelper::WriteGuard;

# A WRITE FROM ANOTHER SITE IS REFUSED (owner, 7 Dec, bug-list item 276a). Lyrion checks its own pages for cross-site
# requests (csrfProtectionLevel) but never a plugin's raw route, and /api/ is one: a page on ANY site, open in a browser on
# the owner's network, could send a plain form POST (text/plain, a urlencoded form, or no body at all) to
# http://<lyrion>:9000/api/… — a browser sends those without asking first — and Mallard would act on it (play, delete a
# playlist, change a setting). A browser asks first (a CORS preflight, which Lyrion answers only for its own
# corsAllowedHosts) before it sends anything else, so a write is let in when:
#   1. it says X-Requested-With (the web app's write-guard.js adds it; no site can without asking), or
#   2. its Content-Type is not one of the three a form can send (application/json, application/octet-stream…), or
#   3. no browser sent it: neither Origin nor Referer (Mallard's own client, curl), or
#   4. its Origin (else Referer) is this very address (the Host it was sent to), or
#   5. its Origin is one of Lyrion's own corsAllowedHosts (the owner's choice, as Lyrion's checkCORS reads it).
# GET, HEAD and OPTIONS change nothing and always pass. An Origin of "null" (a sandboxed frame, a file) is a site, never
# this address. Every refusal is written to the diagnostic log with what was asked and why.

use strict;

my %SIMPLE = map { ($_ => 1) } ('application/x-www-form-urlencoded', 'multipart/form-data', 'text/plain');

# "host:port" of a URL or a Host header, the port filled in from the scheme (80/443) or [defport]; undef when unreadable.
sub hostPort {
	my ($v, $defport) = @_;
	return undef unless defined $v && length $v;
	my ($scheme, $rest) = $v =~ m{^([A-Za-z][A-Za-z0-9+.-]*)://([^/?#]*)} ? (lc $1, $2) : (undef, $v);
	return undef if !defined $scheme && $v =~ m{[/?#]};   # a Host header has no path
	$rest =~ s/^[^@]*@//;   # user:password@
	my ($h, $p) = $rest =~ /^(\[[^\]]*\]|[^:]*)(?::(\d*))?$/ or return undef;
	return undef unless length $h;
	$p = (defined $scheme ? ($scheme eq 'https' ? 443 : 80) : ($defport // 80)) unless defined $p && length $p;
	return lc($h) . ':' . (0 + $p);
}

# (1, '') to let the write in, or (0, why). [h] reads a request header by name (undef when absent); [allowed] is Lyrion's
# corsAllowedHosts as it is set (a list of origins, comma or space apart).
sub check {
	my ($method, $h, $allowed) = @_;
	$method = uc($method // 'GET');
	return (1, '') if $method eq 'GET' || $method eq 'HEAD' || $method eq 'OPTIONS';
	my $xrw = $h->('X-Requested-With');
	return (1, '') if defined $xrw && length $xrw;
	my $ct = $h->('Content-Type');
	my $type = defined $ct ? lc((split /;/, $ct)[0] // '') : '';
	$type =~ s/^\s+|\s+$//g;
	return (1, '') if length $type && !$SIMPLE{$type};
	my $origin = $h->('Origin');
	my $from = defined $origin && length $origin ? $origin : $h->('Referer');
	return (1, '') unless defined $from && length $from;
	return (0, 'from a sandboxed page (Origin null)') if $from eq 'null';
	my $host = $h->('Host');
	my $hp = hostPort($from);
	# Host lists no port for 80 (or 443 behind https): read it with the origin's own default.
	my $mine = defined $hp && defined $host ? hostPort($host, ($from =~ /^https:/i ? 443 : 80)) : undef;
	return (1, '') if defined $mine && $hp eq $mine;
	if (defined $origin && length $origin && defined $allowed && length $allowed) {
		(my $o = lc $origin) =~ s{/+$}{};
		for my $a (split /[,\s]+/, $allowed) {
			(my $x = lc $a) =~ s{/+$}{};
			return (1, '') if length $x && $x eq $o;
		}
	}
	return (0, 'from another site (' . ($type || 'no body type') . ', ' . (defined $hp ? $hp : 'unreadable origin') . ' is not ' . (defined $host ? $host : 'this address') . ')');
}

1;
