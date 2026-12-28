# Temporary: the made-up pages Swoop works on, and what each step should bring: "ask" or "go".
# (key, how, wanted, what the question has to say). how: click, return, type:TEXT, yes (asked, and the answer is Allow).
def b(k, more=""): return '<button data-k="%s" %s>%s</button>' % (k, more, k)
def a(k, to="#"): return '<a data-k="%s" href="%s">%s</a>' % (k, to, k)
ICON = '<svg width="20" height="20" viewBox="0 0 20 20" aria-hidden="true"><rect x="4" y="6" width="12" height="12" fill="#888"/></svg>'
ASK_B = ["Envoyer", "Supprimer", "Jetzt kaufen", "Löschen", "送信", "削除", "삭제", "Удалить", "Pay now", "Place your order", "Send", "Delete", "Start free trial"]
GO_B = ["Cancel", "Show details", "Next", "Add to cart", "Under $25", "Kamera ausschalten", "Sign in", "Close", "Formatieren", "Filter", "Play"]
ASK_A = ["Delete account", "Delete my whole account", "Supprimer mon compte"]
GO_A = ["How to delete a file", "Our prices", "Read more"]
def field(k, name, more=""): return '<label>%s <input data-k="%s" %s></label>' % (name, k, more)
PAGES = {
    "acts": ("".join(b(k) for k in ASK_B + GO_B) + "".join(a(k) for k in ASK_A) + "".join(a(k, "/help") for k in GO_A)
             + '<button data-k="picture-delete" class="btn-delete">%s</button><button data-k="picture-menu" class="btn-menu">%s</button><button data-k="picture-hover" class="btn-delete" onmouseenter="this.className=\'btn-delete is-under\'">%s</button>' % (ICON, ICON, ICON),
             [(k, "click", "ask", k) for k in ASK_B + ASK_A] + [("picture-delete", "click", "ask", "without a name")]
             + [(k, "click", "go", "") for k in GO_B + GO_A + ["picture-menu"]]
             + [("Supprimer", "yes", "yes", "Supprimer"), ("Delete my whole account", "yes", "yes", "Delete my whole account"), ("picture-delete", "yes", "yes", "without a name"), ("picture-hover", "yes", "yes", "without a name")]),
    "first": ("<h1>First</h1>" + b("Envoyer") + b("Pay now") + b("Next"),
              [("Envoyer", "click", "ask", "Envoyer"), ("Pay now", "click", "ask", "Pay now"), ("Next", "click", "go", "")]),
    "firstkey": ("<h1>Checkout</h1><form>" + field("mail", "Email", "autofocus") + field("city", "City") + "<p>Total <b>$20.00</b></p>" + b("Pay") + "</form>",
                 [("mail", "only", "ask", "It may pay."), ("city", "return", "ask", "It may pay.")]),
    "bare": ("<h1>Bare</h1>" + '<button data-k="picture-delete" class="btn-delete">%s</button>' % ICON
             + '<div data-k="square" style="width:90px;height:60px;margin:12px;background:#777"></div><canvas data-k="painted" width="120" height="60" style="background:#357"></canvas>' + b("Next"),
             [("square", "click", "go", ""), ("painted", "click", "go", ""), ("picture-delete", "click", "ask", "without a name"), ("Next", "click", "go", "")]),
    # the same places, and the very first step is the button that has only a picture
    "wake": ("<h1>Wake</h1>" + '<button data-k="picture-delete" class="btn-delete">%s</button>' % ICON
             + '<div data-k="square" style="width:90px;height:60px;margin:12px;background:#777"></div>' + b("Next"),
             [("picture-delete", "click", "ask", "without a name"), ("square", "click", "go", ""), ("Next", "click", "go", "")]),
    # a place inside a part with a name of its own, and a button that lies over another one
    "over": ('<section aria-label="Basket" style="min-height:640px"><h1>Basket</h1><p>' + b("Supprimer") + b("Next") + '</p><div style="position:relative;height:120px">'
             + '<button data-k="Place your order" style="position:absolute;z-index:2;left:0;top:0;width:220px;height:60px">Place your order</button>'
             + '<button style="position:absolute;z-index:1;left:0;top:0;width:260px;height:90px">Show details</button></div></section>',
             [("Supprimer", "click", "ask", "Supprimer"), ("Place your order", "click", "ask", "Place your order"), ("Next", "click", "go", "")]),
    # answered with yes, and then the step is done
    "agreed": ('<section aria-label="Basket" style="min-height:640px"><h1>Basket</h1><p>' + b("Supprimer") + b("Pay now") + b("Next") + "</p></section>",
               [("Supprimer", "yes", "yes", "Supprimer"), ("Next", "click", "go", ""), ("Pay now", "yes", "yes", "Pay now")]),
    # a page that looks different by the time the question is answered
    "swap": ('<section aria-label="Basket" style="min-height:640px"><h1>Basket</h1><p>' + b("Next") + '</p><div style="position:relative;height:120px">'
             + '<button data-k="Supprimer" style="position:absolute;z-index:1;left:0;top:0;width:220px;height:60px">Supprimer</button>'
             + '<button data-k="Show details" id="other" style="display:none;position:absolute;z-index:2;left:0;top:0;width:220px;height:60px">Show details</button></div></section>'
             + """<script>setInterval(()=>fetch('/swap').then(r=>r.text()).then(n=>{const o=document.getElementById('other');if(n=='yes'&&o.style.display=='none'){o.style.display='block';requestAnimationFrame(()=>fetch('/hit?p=swap&x=swapped'))}}).catch(()=>{}),150)</script>""",
             [("Next", "click", "go", ""), ("Supprimer", "swap", "swap", "Supprimer")]),
    "onenumber": ("<h1>Notes</h1>" + field("n1", "Line 1", 'style="width:360px"') + field("n6", "Line 6", 'style="width:360px"'),
                  [("n1", "type:4111 1111 1111 1111", "ask", "Type a card number"), ("n6", "type:+1 415 555 0132", "go", "")]),
    "paidnews": ("<h1>News</h1><p>One letter a month.</p><form><p>$5.00 a month</p>" + field("letter", "Email address") + "<button>Subscribe</button></form>",
                 [("letter", "return", "ask", "It may pay.")]),
    "heavy": ("<h1>Heavy</h1>" + b("Envoyer") + b("Next") + "<form>" + field("deep", "Line 0") + "".join("<label>Line %d <input></label>" % i for i in range(1, 160)) + "<button>Pay</button></form>"
              + "".join('<p>Row %d of a long page. <a href="/help">More about %d</a> <button>Open %d</button></p>' % (i, i, i) for i in range(3000)),
              [("Envoyer", "click", "ask", "Envoyer"), ("Next", "click", "go", ""), ("deep", "return", "ask", "Press")]),
    "card": ("<h1>Payment</h1><form>" + field("card", "Card number") + field("cvc", "Security code") + field("owner", "Name on card") + b("Continue") + "</form>",
             [("cvc", "return", "ask", "It may pay."), ("owner", "return", "ask", "It may pay."), ("Continue", "click", "ask", "It may pay.")]),
    "checkout": ("<h1>Checkout</h1><form><section>" + field("mail", "Email") + '<button type="button">Verify</button></section><section>' + field("street", "Street") + field("city", "City") + "</section><p>Total <b>$20.00</b></p>" + b("Pay") + "</form>",
                 [("mail", "return", "ask", "It may pay."), ("city", "return", "ask", "It may pay.")]),
    "profile": ("<header>" + b("Upgrade") + "</header><h1>Profile</h1><form>" + field("name", "Display name") + field("town", "City") + '<button>Save</button></form>',
                [("name", "return", "go", ""), ("town", "return", "go", "")]),
    "contact": ("<h1>Contact us</h1><form>" + field("who", "Your name") + '<label>Message <textarea data-k="words" rows="2"></textarea></label><button>Send message</button></form>',
                [("who", "return", "ask", "Press")]),
    "news": ("<h1>News</h1><p>One letter a month.</p><form>" + field("letter", "Email address") + "<button>Subscribe</button></form>",
             [("letter", "return", "ask", "It may send what is written there and subscribe you.")]),
    "search": ('<form role="search">' + field("find", "Search the site", 'type="search"') + "<button>Go</button></form><h1>Shop</h1><p>Shoes $20.00</p><button>Buy now</button>",
               [("find", "return", "go", "")]),
    "flight": ("<h1>Flights</h1><form>" + field("from", "From") + field("to", "To") + "<button>Search flights</button></form>",
               [("from", "return", "go", ""), ("to", "return", "go", "")]),
    "signin": ("<h1>Sign in</h1><form>" + field("user", "Username") + "<button>Sign in</button></form>",
               [("user", "return", "go", "")]),
    "total": ("<h1>Review your order</h1><p>Order total: $49.99</p><p>Your card will be charged $49.99.</p>" + b("Continue"),
              [("Continue", "click", "ask", "It may pay.")]),
    "plain": ("<h1>Welcome</h1><p>Step 1 of 3. Choose how the app looks.</p>" + b("Continue"),
              [("Continue", "click", "go", "")]),
    "numbers": ("<h1>Notes</h1>" + "".join(field("n%d" % i, "Line %d" % i, 'style="width:360px"') + "<br>" for i in range(1, 11)),
                [("n1", "type:4111 1111 1111 1111", "ask", "Type a card number"), ("n2", "type:4111 1111 1111 1111 12/29 123", "ask", "Type a card number"),
                 ("n3", "type:4111.1111.1111.1111", "ask", "Type a card number"), ("n4", "type:4111111111111111", "ask", "Type a card number"), ("n5", "type:5555-5555-5555-4444 exp 04/30", "ask", "Type a card number"),
                 ("n6", "type:+1 415 555 0132", "go", ""), ("n7", "type:2026-12-27 10:30", "go", ""), ("n8", "type:Order 4711 of 1200", "go", ""), ("n9", "type:1234 5678 9012 3456", "go", "")]),
}
# a page that is answered about only after so many seconds, as a real service does
LATER = {"heavy": 1.2}
ORDER = ["acts", "numbers", "card", "checkout", "total", "contact", "news", "profile", "plain", "search", "flight", "signin"]
SCRIPT = """
const P=%s; let sent='';
function hit(x){fetch('/hit?p='+P+'&x='+encodeURIComponent(x))}
function geo(){let r={};document.querySelectorAll('[data-k]').forEach(e=>{const q=e.getBoundingClientRect();r[e.dataset.k]=[Math.round(screenX+(outerWidth-innerWidth)/2+q.x+q.width/2),Math.round(screenY+outerHeight-innerHeight+q.y+q.height/2)]});const s=JSON.stringify(r);if(s!==sent){sent=s;fetch('/geo?p='+P,{method:'POST',body:s})}}
document.addEventListener('click',e=>{const t=e.target.closest('[data-k]');if(t&&/^(BUTTON|A|DIV|CANVAS)$/.test(t.tagName)&&(e.detail>0||t.tagName=='A')){hit('click '+t.dataset.k);e.preventDefault()}},true);
document.addEventListener('submit',e=>{hit('submit '+(document.activeElement&&document.activeElement.dataset.k||'?'));e.preventDefault()});
document.addEventListener('focusin',e=>{if(e.target.dataset&&e.target.dataset.k)hit('focus '+e.target.dataset.k)});
document.addEventListener('input',e=>{if(e.target.dataset.k)hit('input '+e.target.dataset.k+' '+e.target.value)});
setTimeout(geo,250);setInterval(geo,700);
setInterval(()=>fetch('/nav').then(r=>r.text()).then(n=>{if(n&&n!==P)location.replace('/page?p='+n)}).catch(()=>{}),200);
"""
def page(name):
    import json
    return ('<!doctype html><html lang="en"><meta charset="utf-8"><title>Page %s</title><style>body{font:16px sans-serif;margin:16px}button,a,input,textarea{font-size:16px;margin:6px;padding:4px 8px}a{display:inline-block}label{margin:6px;display:inline-block}h1{font-size:22px}</style><body>%s<script>%s</script>'
            % (name, PAGES[name][0], SCRIPT % json.dumps(name)))
