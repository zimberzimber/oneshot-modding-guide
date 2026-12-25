**Vanilla OneShot does not parse translation files safely, which may be exploited by bad actors.**
A malicious translation file may execute arbitrary code on your machine once loaded by the game.

While you may receive a translation from someone you trust, you won't know if they're compromised either.
So to reiterate a very important rule:
**Don't blindly accept and execute files from other people, especially if you're not expecting them.**

With that said, you have two options of dealing with that:

## Inspect Translations Yourself
Look for anything that looks like code throughout the entire translation before loading it.

## Patch the Script
I've modified the vanilla script so it loads the text safely.
Simply replace vanilla's `i18n_Language` script with it.
See [[Script Layer]] on how to make script changes.

```embed-ruby
{
	"PATH": "vault://Assets/vanilla_i18n_security_patch.rb",
	"TITLE": "Vanilla i18n Security Patch"
}
```