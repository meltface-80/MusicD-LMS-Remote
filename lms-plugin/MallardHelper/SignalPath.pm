package Plugins::MallardHelper::SignalPath;

# THE SIGNAL PATH (owner, 4 Dec, item 180: "The signal path must be honest, and the phone can verify and confirm this back
# to the plugin, like mandarin and mandarin bridge"). Each track the phone plays away: what the plugin did to it, read from
# the files themselves — the source's own header (a FLAC's STREAMINFO; else what Lyrion's library says), the Opus file's own
# header gain — never from the settings; and what the phone reports it did (POST /mallard/api/phone/path: its decoder, what
# came out of it, the header gain it applied, its ReplayGain, where the sound went). A step the phone hasn't confirmed is
# said to be unconfirmed, and the tick on the first line is there only when the phone's report matches what was made.
# Mandarin's shape (now_playing.signal): { lines: [what plays, how], steps: [{ kind, title, detail, quality }] }, quality
# lossless (nothing changed), enhanced (changed on purpose), lossy, pending (not confirmed). Pure but for the readers.

use strict;
use Plugins::MallardHelper::Albums;

my $A = 'Plugins::MallardHelper::Albums';
my $DOT = " \x{b7} ";
my $MINUS = "\x{2212}";

# A FLAC file's own STREAMINFO: { rate, bits, ch }, or undef (not a FLAC, or unreadable). Its first metadata block always.
sub flacInfo {
	my $path = shift;
	open(my $fh, '<', $path) or return undef;
	binmode $fh;
	my $head = '';
	my $n = read($fh, $head, 4 + 4 + 18);
	close $fh;
	return undef unless defined $n && $n == 26 && substr($head, 0, 4) eq 'fLaC' && (ord(substr($head, 4, 1)) & 0x7f) == 0;
	my @b = map { ord } split //, substr($head, 8 + 10, 8);
	my $rate = ($b[0] << 12) | ($b[1] << 4) | ($b[2] >> 4);
	my $ch = (($b[2] >> 1) & 7) + 1;
	my $bits = ((($b[2] & 1) << 4) | ($b[3] >> 4)) + 1;
	return $rate ? { rate => 0 + $rate, bits => 0 + $bits, ch => 0 + $ch } : undef;
}

# One Ogg page's payload from [fh] (its header, lacing and body), or undef.
sub _page {
	my $fh = shift;
	my $h = '';
	my $n = read($fh, $h, 27);
	return undef unless defined $n && $n == 27 && substr($h, 0, 4) eq 'OggS';
	my $t = '';
	read($fh, $t, ord(substr($h, 26, 1)));
	my $l = 0; $l += ord for split //, $t;
	my $p = '';
	read($fh, $p, $l);
	return $p;
}
# How an Ogg Opus file was made, from the file itself: { gainDb: its header gain (OpusHead output gain, Q7.8 dB), mark: its
# MALLARD comment (OpusTags; "f64" when made in 64-bit float, Opus.pm), "" if none, kbps: the bitrate opusenc was given
# (its own ENCODER_OPTIONS comment, "--bitrate 96"; item 278: the file's, never the form asked for), undef if it says none },
# or undef (not an Ogg Opus).
sub opusMade {
	my $path = shift;
	open(my $fh, '<', $path) or return undef;
	binmode $fh;
	my $head = _page($fh);
	my $tags = _page($fh);
	close $fh;
	return undef unless defined $head && length($head) >= 19 && substr($head, 0, 8) eq 'OpusHead';
	my $g = unpack('v', substr($head, 16, 2));
	$g -= 65536 if $g >= 32768;
	my ($mark, $kbps) = ('', undef);
	if (defined $tags && length($tags) >= 16 && substr($tags, 0, 8) eq 'OpusTags') {
		my $at = 12 + unpack('V', substr($tags, 8, 4));   # past the vendor string
		my $count = $at + 4 <= length $tags ? unpack('V', substr($tags, $at, 4)) : 0;
		$at += 4;
		for (1 .. $count) {
			last if $at + 4 > length $tags;
			my $len = unpack('V', substr($tags, $at, 4));
			last if $at + 4 + $len > length $tags;
			my $c = substr($tags, $at + 4, $len);
			$at += 4 + $len;
			if ($c =~ /^MALLARD=(.*)$/si) { $mark = $1 }
			elsif ($c =~ /^ENCODER_OPTIONS=.*--bitrate[ =]([0-9]+)/si) { $kbps = 0 + $1 }
		}
	}
	return { gainDb => $g / 256, mark => $mark, kbps => $kbps };
}

sub _kHz { my $r = shift; my $s = $A->can('rateShort')->($r); defined $s ? "$s kHz" : '' }
sub _db { $A->can('dbText')->(shift) }
sub _pcm { my $p = shift // ''; $p eq 'float' ? 'float' : $p =~ /^(\d+)$/ ? $1 : '' }
sub _bitsOf { my $p = _pcm(shift); $p eq 'float' ? 24 : $p ne '' ? 0 + $p : 0 }
sub _step { my ($kind, $title, $detail, $quality) = @_; { kind => $kind, title => $title, detail => $detail, quality => $quality } }
sub _kbps { my $f = shift // ''; $f =~ /^opus(128|96)?$/ ? ($1 || 256) : 0 }

# The source in words: "Qobuz · FLAC 16-bit 44.1 kHz 2ch", and the short form the first line names ("FLAC 16/44.1").
sub _source {
	my $s = shift || {};
	my $short = $A->can('formatOf')->({ type => $s->{type}, rate => $s->{rate}, bits => $s->{bits}, bitrate => $s->{bitrate} });
	my $name = $short ? (split / /, $short->{text})[0] : uc($s->{type} // '');
	my $long = join ' ', grep { length } ($name, ($s->{bits} ? "$s->{bits}-bit" : ''), ($s->{rate} ? _kHz($s->{rate}) : ''), ($s->{ch} ? "$s->{ch}ch" : ''));
	$long = "$s->{service}$DOT$long" if $s->{service};
	$long .= $s->{read} && $s->{read} eq 'file' ? ', read from the file itself' : $s->{read} ? ", as Lyrion's library has it" : '';
	return ($short, $long);
}

# The phone's copy against the plugin's own file [file] ({ bytes, kind: "sha256"|"sha1", hash }, read by ApiSignal): the same
# length and the same digest, or it isn't the file the plugin has (item 278). Reasons go on [wrong] (it differs) or [unsure]
# (it can't be told yet: the phone has only part of it).
sub _bytes {
	my ($file, $ph, $wrong, $unsure) = @_;
	return push @$unsure, "The plugin hasn\x{2019}t the file it sent, so the phone\x{2019}s copy can\x{2019}t be checked against it" unless $file && $file->{bytes};
	return push @$unsure, "The phone hasn\x{2019}t the whole file yet, so its bytes can\x{2019}t be compared" unless defined $ph->{bytes};
	return push @$wrong, "The phone\x{2019}s copy is $ph->{bytes} bytes, the plugin\x{2019}s $file->{bytes}" if $ph->{bytes} != $file->{bytes};
	my $theirs = $file->{kind} ? $ph->{$file->{kind}} : undef;
	return push @$unsure, "The phone\x{2019}s copy couldn\x{2019}t be compared byte for byte" unless defined $file->{hash} && defined $theirs && length $theirs;
	push @$wrong, "The phone\x{2019}s copy isn\x{2019}t byte for byte the plugin\x{2019}s" if lc($theirs) ne lc($file->{hash});
}

# Where the phone gave the header gain back (item 278, Mandarin's item 585: decoded without it, so nothing is clipped).
sub _given {
	my ($ph, $room) = @_;
	my $by = $ph ? $ph->{gainBy} // '' : '';
	my $back = $ph && defined $ph->{gainBackDb} ? $ph->{gainBackDb} : undef;
	return '; the phone gives it back in float after decoding, where nothing is clipped' if $by eq 'float';
	return '; given back by the DAC' . "\x{2019}" . 's own volume' . (defined $back && abs($back - $room) >= 0.01 ? ', ' . _db($back) . ' of it (the DAC' . "\x{2019}" . 's top)' : '') if $by eq 'dac';
	return '; given back by the software volume' . (defined $back && abs($back - $room) >= 0.01 ? ', ' . _db($back) . ' of it (as far as full level)' : '') if $by eq 'software';
	return "; not given back: the volume is fixed, so the track plays " . sprintf('%g', $room) . ' dB quieter' if $by eq 'none';
	return '; the decoder applies it';
}

# { format, signal, confirmed } for one track: [f] { form, source, made, file, phone } (see the top). Short, in the order it is
# done (owner, 4 Dec, item 182): what the plugin did, each step once — its working precision first, the headroom, the rate, the
# Opus, the level given back in the file's header — then the phone confirming what it received. The +3 dB is said ONCE: the
# plugin writes it, the phone gives it back. WHICH WAY it was made is read from the file the phone played (its MALLARD comment,
# as the phone reports it; else the plugin's own copy): "f64", 64-bit float for everything (owner, 4 Dec, item 184: "64 bit
# float", the float and headroom steps with no note: they explain themselves), else SoX's way as it was.
# THE TICK (item 278) is the phone's copy being the plugin's file, and nothing less: what the plugin made is read from its own
# file (never the phone's word for it), the phone's decoder must be one that applies the header gain the file carries, the
# copy the phone played must be marked as the plugin's is, and its length and digest must be the file's. A difference is
# "Not what was sent"; what can't be told yet (the phone holds only part of it, an older Mallard says less) is "not
# confirmed", pending, never a tick. Samples the phone held at full scale (clipped) take the tick off the first line too.
sub build {
	my $f = shift;
	my $kbps = _kbps($f->{form});
	my $src = $f->{source} || {};
	my ($short, $long) = _source($src);
	my $ph = $f->{phone};
	my @steps = (_step('source', 'Source', length $long ? $long : 'Not known', $short && $short->{kind} eq 'lossy' ? 'lossy' : 'lossless'));
	my ($sent, @how, @wrong, @unsure);
	(my $dec = $ph ? $ph->{decoder} // '' : '') =~ s/^libopus(?=libopus)//;   # media3 names it "libopus" + its version, "libopus 1.5.2"
	if ($kbps) {
		my $made = $f->{made};
		$kbps = $made->{kbps} if $made && $made->{kbps};   # the file's own bitrate, whatever was asked
		push @wrong, "The plugin\x{2019}s file is Opus $kbps kbps, not the " . _kbps($f->{form}) . ' kbps asked for' if $kbps != _kbps($f->{form});
		# What the plugin made: its file's header gain says whether the headroom went in (Opus.pm makes the two together). With
		# no file to read, the phone's word is used for the WORDS only.
		my $gain = $made && defined $made->{gainDb} ? $made->{gainDb} : ($ph && defined $ph->{headerGainDb} ? $ph->{headerGainDb} : undef);
		my $room = defined $gain && $gain > 0.01 ? $gain : 0;
		my $db = sprintf('%g', $room);
		my $mark = $ph && defined $ph->{made} ? $ph->{made} : $made && defined $made->{mark} ? $made->{mark} : '';
		my $f64 = $mark eq 'f64';
		my $rate = $src->{rate} || 0;
		if ($f64) {   # Opus.pm's 64-bit float way: decoded to 64-bit float, mallarddsp's headroom and soxr resampling in it
			push @steps, _step('decode', '64-bit float', '', 'lossless');
			push @steps, _step('headroom', "Headroom ${MINUS}$db dB", '', 'enhanced') if $room;
		} else {   # SoX's way: SoX reads a FLAC itself; anything else comes through Lyrion's own decoder first
			push @steps, _step('decode', 'To 32-bit, 64-bit float maths', (($src->{type} // '') =~ /^(?:flc|flac)$/ ? 'SoX reads the FLAC'
				: "Lyrion's own decoder, then SoX") . ': 32-bit samples, its headroom and resampling worked in 64-bit float', 'lossless');
			push @steps, _step('headroom', "Headroom ${MINUS}$db dB", "Before resampling, so peaks between samples aren\x{2019}t clipped", 'enhanced') if $room;
		}
		push @steps, $rate == 48000 ? _step('resample', '48 kHz', 'Already 48 kHz: not resampled', 'lossless')
			: _step('resample', 'Resampled to 48 kHz', ($rate ? 'From ' . _kHz($rate) . ', ' : '') . ($f64 ? "by SoX\x{2019}s resampler" : 'by SoX') . ' at its very high quality', 'enhanced');
		push @steps, _step('encode', "Opus $kbps kbps", ($f64 ? 'The plugin hands opusenc 32-bit float, all Opus takes' : 'SoX hands opusenc 32-bit float')
			. '; VBR, lossy, as every Opus is', 'lossy');
		push @steps, _step('gain', "+$db dB", "Written in the Opus file\x{2019}s header, giving the level back" . _given($ph, $room), 'enhanced') if $room;
		push @how, "Headroom ${MINUS}$db dB${DOT}+$db dB in the header" if $room;
		my $bits = $ph ? _bitsOf($ph->{pcm}) : 24;
		if ($ph) {
			push @wrong, 'The phone decoded something other than the 48 kHz Opus the plugin made' unless ($ph->{rate} // 0) == 48000 && _pcm($ph->{pcm}) ne '';
			if (!$made) {
				push @unsure, "The plugin no longer has the file it made, so the phone\x{2019}s copy can\x{2019}t be checked against it";
			} else {
				my $has = $made->{gainDb} // 0;
				my $applied = $ph->{headerGainDb};
				if (abs($has) >= 0.01) {
					if ($dec !~ /^libopus/) { push @unsure, ($dec ne '' ? "Decoded by $dec" : "The phone didn\x{2019}t name its decoder") . ", which isn\x{2019}t known to apply the header gain" }
					elsif (!defined $applied) { push @unsure, "The phone didn\x{2019}t say what header gain it applied" }
					elsif (abs($applied - $has) >= 0.01) { push @wrong, 'The phone applied ' . _db($applied) . ' of header gain, the file carries ' . _db($has) }
				} elsif (defined $applied && abs($applied) >= 0.01) {
					push @wrong, 'The phone applied ' . _db($applied) . " of header gain, the plugin\x{2019}s file carries none";
				}
				my $want = $made->{mark} // '';
				if (!defined $ph->{made}) { push @unsure, "This Mallard doesn\x{2019}t say which copy it played" }
				elsif ($ph->{made} ne $want) { push @wrong, 'The phone played a copy made ' . ($ph->{made} eq 'f64' ? 'in 64-bit float' : "SoX\x{2019}s way")
					. ", the plugin\x{2019}s is made " . ($want eq 'f64' ? 'in 64-bit float' : "SoX\x{2019}s way") }
				_bytes($f->{file}, $ph, \@wrong, \@unsure);
			}
		}
		$sent = "Opus $kbps kbps$DOT" . ($bits || 24) . '/48';
	} else {
		push @steps, _step('sent', 'Sent as it is', 'The file itself, untouched by Lyrion or the plugin', 'lossless');
		my $bits = $ph ? _bitsOf($ph->{pcm}) : 0;
		if ($ph) {
			if (!$src->{rate}) { push @unsure, "The source\x{2019}s rate isn\x{2019}t known, so what the phone decoded can\x{2019}t be checked against it" }
			elsif (($ph->{rate} // 0) != $src->{rate} || ($src->{bits} && $bits < $src->{bits})) { push @wrong, 'The phone decoded something other than the file' }
			_bytes($f->{file}, $ph, \@wrong, \@unsure);
		}
		$sent = $short ? $short->{text} : 'The file';
	}
	my $ok = $ph && !@wrong && !@unsure ? 1 : 0;
	my $clipped = $ph && $ph->{clipped} ? $ph->{clipped} : 0;
	my $line0 = $sent . ($kbps ? ($short ? "${DOT}from $short->{text}" : '') : "${DOT}as it is");
	my $said = ', as the phone reports it';
	if ($ph) {
		my $pcm = _pcm($ph->{pcm});
		my $out = ($pcm eq 'float' ? '32-bit float (24-bit precision)' : $pcm ne '' ? "$pcm-bit" : 'samples') . ($ph->{rate} ? ', ' . _kHz($ph->{rate}) : '') . ($ph->{ch} ? ", $ph->{ch}ch" : '');
		push @steps, _step('phone', 'On the phone: ' . ($ok ? "$sent \x{2713}" : 'not confirmed'), ($dec ne '' ? "Decoded by $dec to " : 'Decoded to ') . $out . $said,
			$ok ? 'lossless' : @wrong ? 'lossy' : 'pending');
		push @steps, _step('mismatch', 'Not what was sent', join('; ', @wrong), 'lossy') if @wrong;
		push @steps, _step('unverified', 'Not confirmed yet', join('; ', @unsure), 'pending') if @unsure && !@wrong;
		if (defined $ph->{gainDb} && abs($ph->{gainDb}) >= 0.05) {
			push @steps, _step('replaygain', 'ReplayGain ' . _db($ph->{gainDb}), 'Volume levelling on the phone, each sample in double precision' . $said, 'enhanced');
			push @how, 'ReplayGain ' . _db($ph->{gainDb});
		}
		if ($clipped) {
			push @steps, _step('clipped', 'Clipped', "$clipped " . ($clipped == 1 ? 'sample' : 'samples') . " held at full scale on the phone$said", 'lossy');
			push @how, "$clipped clipped";
		}
		if (($ph->{out} // '') eq 'usb') {
			my $w = ($ph->{outBits} ? "$ph->{outBits}-bit" : 'PCM') . ($ph->{outRate} ? ' ' . _kHz($ph->{outRate}) : '');
			push @steps, _step('output', 'USB DAC', "$w, by Mallard's own USB driver: each sample its own word, no mixer$said", 'lossless');
			push @how, 'USB DAC ' . ($ph->{outBits} && $ph->{outRate} ? "$ph->{outBits}/" . $A->can('rateShort')->($ph->{outRate}) : '');
		} else {
			push @steps, _step('output', "Android's audio", '32-bit float' . ($ph->{outRate} ? ' at ' . _kHz($ph->{outRate}) : '') . " to Android, whose mixer and the phone's volume take it from there$said", 'pending');
		}
	} else {
		push @steps, _step('phone', 'On the phone', 'Not confirmed by the phone yet', 'pending');
	}
	my $clean = $ok && !$clipped;
	my @lines = ($line0 . ($clean ? " \x{2713}" : ''));
	push @lines, join($DOT, @how) if @how;
	my $kind = $kbps ? 'opus' : $short ? $short->{kind} : 'lossless';
	return { format => { kind => $kind, text => $line0 }, signal => { lines => \@lines, steps => \@steps }, confirmed => $clean ? 1 : 0 };
}

# What each phone's player last confirmed: { id, form, signal, format, confirmed }, for its Now playing (ApiZones).
my %SEEN;
sub seen { my ($player, $v) = @_; $SEEN{$player} = $v if @_ > 1; $SEEN{$player} }

1;
