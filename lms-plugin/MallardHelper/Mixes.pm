package Plugins::MallardHelper::Mixes;

# LYRION'S OWN MIXES IN MALLARD (bug-list item 297; a user, 14 Dec: "support the plugins that aren't apps, and show my
# existing Dynamic Playlists"). Two of Lyrion's plugins fill a player's queue by themselves and have no menu Mallard's
# Apps can show: Random Mix (Lyrion's own RandomPlay: `randomplay track|album|contributor|year|disable`,
# `randomplayisactive` → the mix playing, '' for none) and Dynamic Playlists (AF-1's DynamicPlaylists4: `dynamicplaylist
# playlists` → { id: {name, playlistcategory, parameters…} }, `dynamicplaylist playlist play playlistid:`, `… stop`,
# `dynamicplaylist isactive` → the id playing). Don't Stop The Music has its place already (each player's settings, ApiPlayers.pm).
# The pure part, held by mixes.t; ApiMixes.pm asks Lyrion.
#   randomOut($have, $active)          { have, active (a mode id or null), modes [{id, label}] }
#   dynamicOut($have, $results, $active)   { have, active (the id playing, or null), playlists [{id, name, category}], more (those that ask for choices) }

use strict;

# Random Mix's modes, Lyrion's order (its own menu: Song Mix, Artist Mix, Album Mix, Year Mix); a "work" mix isn't in 9.0.
our @MODES = ([track => 'Songs'], [contributor => 'Artists'], [album => 'Albums'], [year => 'Years']);
my %MODE = map { ($_->[0] => 1) } @MODES;

sub isMode { my $m = shift; defined $m && !ref $m && $MODE{$m} ? 1 : 0 }

sub randomOut {
	my ($have, $active) = @_;
	$active = defined $active && !ref $active ? lc "$active" : '';
	return { have => ($have ? \1 : \0), active => ($MODE{$active} ? $active : undef),
		modes => [ map { { id => $_->[0], label => $_->[1] } } @MODES ] };
}

# A name as the plugin may give it: text, trimmed, tags and entities of its HTML out.
sub _plain {
	my $s = shift;
	return '' unless defined $s && !ref $s;
	$s = "$s"; $s =~ s/<[^>]*>//g;
	$s =~ s/&amp;/&/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&quot;/"/g; $s =~ s/&#0?39;/'/g;
	$s =~ s/^\s+|\s+$//g; $s =~ s/\s+/ /g;
	return $s;
}

sub dynamicOut {
	my ($have, $results, $active) = @_;
	my $all = ref $results eq 'HASH' && ref $results->{playlists} eq 'HASH' ? $results->{playlists} : {};
	my (@out, $more);
	for my $id (keys %$all) {
		my $p = $all->{$id};
		next unless ref $p eq 'HASH';
		my $name = _plain($p->{name});
		next unless length $name;
		# one that asks for choices (a genre, a year…) is played in Lyrion, where they are asked
		if (ref $p->{parameters} eq 'HASH' && %{ $p->{parameters} }) { $more++; next }
		push @out, { id => "$id", name => $name, category => _plain($p->{playlistcategory}) };
	}
	@out = sort { lc $a->{category} cmp lc $b->{category} || lc $a->{name} cmp lc $b->{name} || $a->{id} cmp $b->{id} } @out;
	$active = defined $active && !ref $active ? "$active" : '';
	return { have => ($have ? \1 : \0), active => (length $active && $active ne '0' ? $active : undef), playlists => \@out, more => 0 + ($more || 0) };
}

1;
