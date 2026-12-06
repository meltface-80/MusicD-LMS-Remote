package Plugins::MallardHelper::SortKeys;

# THE LIBRARY'S SORT AS SEVERAL KEYS (bug-list item 273) = lib/sortkeys.js: `sort` one id or several in order ("artist,released",
# or the key repeated), `dir` each key's direction in the same places; each id once, four at most, the invalid left out; none
# valid is album in the first direction. lib/plugin-parity-sort.test.js runs both. Change one, change both.

use strict;

use constant MAX => 4;

# A value's comma-separated parts, a list's in turn (as JavaScript's String(x ?? "").split(","): an empty value is one part).
sub _parts {
	my $v = shift;
	return map { my @p = split /,/, $_, -1; @p ? @p : ('') } map { defined $_ && !ref $_ ? "$_" : '' } (ref $v eq 'ARRAY' ? @$v : ($v));
}

# The keys in order: [{ id, desc (1/0) }]; [valid] a hash of the ids allowed.
sub sortKeys {
	my ($sort, $dir, $valid) = @_;
	my @dirs = _parts($dir);
	my @ids = _parts($sort);
	my (@out, %seen);
	for my $i (0 .. $#ids) {
		my $id = $ids[$i];
		next unless $valid->{$id} && @out < MAX && !$seen{$id};
		$seen{$id} = 1;
		push @out, { id => $id, desc => (defined $dirs[$i] && $dirs[$i] eq 'desc') ? 1 : 0 };
	}
	return @out ? \@out : [ { id => 'album', desc => (defined $dirs[0] && $dirs[0] eq 'desc') ? 1 : 0 } ];
}

# The keys written back as a view keeps them: ("artist,released", "asc,desc").
sub sortText {
	my $keys = shift;
	return (join(',', map { $_->{id} } @$keys), join(',', map { $_->{desc} ? 'desc' : 'asc' } @$keys));
}

# For the parity test: the keys as text, from a list of the ids allowed.
sub _text { my ($sort, $dir, $valid) = @_; return [ sortText(sortKeys($sort, $dir, { map { ($_ => 1) } @$valid })) ] }

1;
