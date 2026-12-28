# The uninstaller on made-up apps: one that is opened while the question stands, one that is closed, one that is only reset.
source "$Z/remove.sh"
section "uninstaller: the made-up apps"
closewin; quit || force
for n in Late Plain Fresh; do low_=$(echo $n | tr A-Z a-z); mkapp $A/Probe$n.app com.probe.$low_; full com.probe.$low_; done; put "$HOME/Documents/ProbePlain notes.txt" "written with ProbePlain"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f $A/Probe*.app 2>/dev/null
start; cleaner; only; apps_open; page; shot remove-list
section "uninstaller: the app is opened while the question stands"
B=$(state com.probe.late); try "opened during the question"; pick ProbeLate; had "its page" onpage com.probe.late; had "its data" eq "$(places com.probe.late)" 6; ask Uninstall remove-late; had "the question" asks remove-late; had "it did not run" not runs $A/ProbeLate.app
N0=$(trash); opened $A/ProbeLate.app; had "it runs now" runs $A/ProbeLate.app; go remove-late; did "the question is answered" closed; did "Perch says something" says .
saw "Perch says to quit it first" says '^Quit ProbeLate first\.$'; saw "the app stays" is $A/ProbeLate.app; saw "its data is as it was" intact "$B" "$(state com.probe.late)"; saw "nothing came into the Trash" eq "$(trash)" "$N0"; saw "it still runs" runs $A/ProbeLate.app
try "its Quit button, then uninstall"; had "the button is there" grep -q 'AXButton desc="Quit ProbeLate"' "$T/page.txt"; had "it runs" runs $A/ProbeLate.app; tap 'AXButton desc="Quit ProbeLate"' 1 3; did "it quit" not runs $A/ProbeLate.app
ask Uninstall remove-late2; did "the question" asks remove-late2; go remove-late2; did "the app went" gone $A/ProbeLate.app; saw "all its data went" eq "$(places com.probe.late)" 0; saw "Perch says so" says '^ProbeLate is in the Trash, with .* MB in all\.$'
section "uninstaller: an app that is closed, and a reset"
try "uninstall"; pick ProbePlain; had "its page" onpage com.probe.plain; had "its data" eq "$(places com.probe.plain)" 6; had "a document of it" is "$HOME/Documents/ProbePlain notes.txt"; rows remove-plain; ask Uninstall remove-plain; had "the question" asks remove-plain; N0=$(trash); go remove-plain; did "the app went" gone $A/ProbePlain.app
saw "all its data went" eq "$(places com.probe.plain)" 0; saw "Perch says so" says '^ProbePlain is in the Trash, with .* MB in all\.$'; saw "it all lies in the Trash" eq "$(trash)" $((N0+7)); saw "the document stays" is "$HOME/Documents/ProbePlain notes.txt"
try "reset"; pick ProbeFresh; had "its page" onpage com.probe.fresh; had "its data" eq "$(places com.probe.fresh)" 6; ask Reset remove-fresh; had "the question" asks remove-fresh; go remove-fresh; did "the question is answered" closed; did "Perch says something" says .; saw "all its data went" eq "$(places com.probe.fresh)" 0; saw "the app stays" is $A/ProbeFresh.app; saw "Perch says it is reset" says '^ProbeFresh is reset\. .* MB of its data is in the Trash\.$'
kill_ ProbeLate.app; rm -rf $A/ProbeLate.app $A/ProbeFresh.app $A/ProbePlain.app; quit || force; counts
