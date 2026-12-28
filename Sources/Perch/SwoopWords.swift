import Foundation

// The words of SwoopRules in the other languages macOS comes in, and a few more in English. The
// lists in SwoopRules come first. What they do not know is looked up here.
//
// A word counts wherever it stands by itself on a button. With "^" only at the start: Italian
// "pubblica" also means public. With "=" only when it is all a button says: "commander" is on many
// a page, and "Commander" alone orders. Accents and capitals make no difference.

enum SwoopWords {
    private static let table: [(SwoopStake, String)] = [
        // English
        (.pay, "one-click order, 1-click order, order with 1-click, place bet, place your bet, bet now, submit bid, place your bid, place trade, =swap, =tip, send tip, leave a tip, =deposit, deposit now, deposit funds, =invest, invest now, continue to payment, proceed to payment, go to payment, start membership, start my membership, start plan, activate plan, enroll now, request ride, =check-out, =refund, refund payment, issue refund"),
        (.delete, "revoke, unpublish, purge, =terminate, format disk, format drive, format card, format volume, =format now, cancel my plan, cancel trial, cancel my trial, cancel appointment, cancel my appointment, archive this repository, =trash can, =trashcan, =wastebasket, =garbage can, account removal, confirm removal, confirm account deactivation, confirm deactivation, unsend"),
        (.send, "=push, push commits, sync changes, =paper plane, =paperplane, schedule message, schedule email"),
        (.post, "=schedule, schedule post, schedule tweet, start streaming, start broadcast, create issue, start live stream, start livestream, make public, create release"),
        (.submit, "=commit, commit changes, commit to, close issue, close pull request, finish quiz, end quiz, finish test, end test, finish exam, end exam, =vote, cast vote, cast my vote, cast your vote"),
        (.sign, "i accept, accept agreement, accept the agreement, accept license, accept the license, accept offer, accept quote, accept contract, accept proposal, i consent, give consent, =grant, grant permission, i have read and"),
        (.install, "update now, update all, relaunch to update, add to chrome, add to firefox, add to edge, add to brave, add extension"),
        (.end, "logout, signout, log off, logoff, shutdown, reboot"),

        // German
        (.pay, "kaufen, bestellen, zahlungspflichtig, bestellung abschließen, bestellung aufgeben, bestellung bestätigen, kauf abschließen, kauf bestätigen, bezahlen, =zahlen, jetzt zahlen, zahlung bestätigen, zahlung ausführen, zur kasse, zur zahlung, abonnieren, abo abschließen, abo starten, =spenden, jetzt spenden, =buchen, jetzt buchen, verbindlich buchen, kostenpflichtig buchen, zahlungspflichtig buchen, buchung bestätigen, buchung abschließen, =reservieren, jetzt reservieren, überweisen, guthaben aufladen, =auszahlen, =mieten, jetzt mieten, kostenlos testen, gratis testen, =upgraden, jetzt upgraden, =bieten, jetzt bieten, gebot abgeben, vorbestellen, abo verlängern, =verlängern, =kasse, testversion starten, abonnement abschließen, =erstatten, =rückerstatten, überweisung ausführen, überweisung bestätigen, überweisung freigeben, tan bestätigen"),
        (.delete, "löschen, entfernen, verwerfen, nicht sichern, nicht speichern, zurücksetzen, papierkorb legen, papierkorb verschieben, papierkorb bewegen, papierkorb entleeren, papierkorb leeren, stornieren, =kündigen, abo kündigen, konto schließen, konto deaktivieren, überschreiben, =ersetzen, benutzerkonto deaktivieren, mein konto deaktivieren, =veröffentlichung zurückziehen, =widerrufen, zugriff widerrufen, kontolöschung, veröffentlichung aufheben, löschung bestätigen, änderungen verwerfen, einladung widerrufen, abonnement kündigen, testversion kündigen, in den papierkorb, jetzt kündigen, vertrag kündigen, mitgliedschaft kündigen"),
        (.send, "senden, absenden, abschicken, verschicken, versenden, einladen"),
        (.post, "posten, veröffentlichen, kommentieren, jetzt teilen, twittern, =antworten, =kommentar, kommentar erstellen, kommentar schreiben, =antwort, veröffentlichung bestätigen"),
        (.submit, "einreichen, =abgeben, bewertung abgeben, übermitteln, =bestätigen, jetzt bewerben, quiz beenden, test beenden, prüfung beenden, =zusammenführen, =freigeben"),
        (.sign, "zustimmen, stimme zu, einverstanden, akzeptieren und, annehmen und, bedingungen akzeptieren, einladung annehmen, unterschreiben, unterzeichnen, signieren, genehmigen, autorisieren, erlauben, zulassen"),
        (.install, "installieren, deinstallieren"),
        (.end, "abmelden, ausloggen, herunterfahren, =ausschalten, jetzt ausschalten, computer ausschalten, mac ausschalten, rechner ausschalten, neu starten, neustart, neustarten"),
        (.leave, "=beenden, sofort beenden"),

        // French
        (.pay, "acheter, j'achète, payer, je paie, =commander, je commande, commander maintenant, passer commande, passer la commande, valider la commande, valider ma commande, confirmer la commande, confirmer ma commande, finaliser la commande, finaliser ma commande, finaliser l'achat, finaliser mon achat, confirmer l'achat, valider le panier, valider mon panier, valider le paiement, confirmer le paiement, effectuer le paiement, procéder au paiement, passer au paiement, aller au paiement, passer à la caisse, s'abonner, m'abonner, je m'abonne, souscrire, faire un don, =donner, je donne, =réserver, réserver maintenant, confirmer la réservation, valider la réservation, faire un virement, effectuer le virement, recharger mon compte, essai gratuit, essayer gratuitement, précommander, =louer, enchérir, renouveler, payez, achetez, commandez, réservez, abonnez-vous, confirmez le paiement, =paiement, =mettre à niveau, =mise à niveau, passer une commande, période d'essai, =rembourser, obligation de paiement, =virer"),
        (.delete, "supprimer, retirer, effacer, =jeter, ne pas enregistrer, réinitialiser, vider la corbeille, vider le panier, placer dans la corbeille, mettre à la corbeille, déplacer vers la corbeille, annuler la commande, annuler ma commande, annuler la réservation, annuler ma réservation, annuler l'abonnement, annuler mon abonnement, résilier, fermer le compte, fermer mon compte, désactiver le compte, désactiver mon compte, abandonner les modifications, écraser, =remplacer, supprimez, effacez, enlever, dépublier, =révoquer, la suppression, annuler les modifications, ignorer les modifications, annuler la publication, annuler la souscription, révoquer l'invitation, annuler l'invitation"),
        (.send, "envoyer, expédier, inviter, envoyez, invitez"),
        (.post, "publier, poster, tweeter, commenter, =répondre, partager maintenant, publiez, =commentaire, confirmer la publication"),
        (.submit, "soumettre, =valider, =confirmer, =rendre, =remettre, =déposer, =postuler, postuler maintenant, terminer le test, terminer le quiz, =fusionner, confirmez, =envoi"),
        (.sign, "signer, j'accepte, accepter et, accepter les conditions, accepter l'invitation, je suis d'accord, approuver, autoriser, signez, autorisez"),
        (.install, "installer, désinstaller, installez"),
        (.end, "se déconnecter, me déconnecter, =déconnecter, déconnexion, =éteindre, éteindre maintenant, éteindre l'ordinateur, éteindre le mac, redémarrer, =tout arrêter, fermer la session"),
        (.leave, "=quitter, forcer à quitter"),

        // Spanish
        (.pay, "comprar, =compra, compra ahora, pagar, paga ahora, realizar pedido, realizar el pedido, hacer pedido, hacer el pedido, realizar pago, realizar el pago, confirmar pedido, confirmar el pedido, confirmar compra, confirmar la compra, confirmar pago, confirmar el pago, finalizar compra, finalizar la compra, finalizar pedido, completar compra, completar la compra, completar pedido, completar el pedido, tramitar pedido, tramitar el pedido, proceder al pago, ir al pago, continuar al pago, pasar por caja, =pedir, pedir ahora, ordenar ahora, suscribirse, suscribirme, suscríbete, donar, dona ahora, =reservar, reservar ahora, reserva ahora, confirmar reserva, confirmar la reserva, recargar saldo, =retirar, prueba gratis, prueba gratuita, probar gratis, =alquilar, pujar, renovar, compre ahora, pague ahora, transferir dinero, transferir ahora, transferir fondos, hacer una transferencia, suscribir, =mejorar, mejorar plan, mejora tu plan, proceder con la compra, =reembolsar, =transferir"),
        (.delete, "eliminar, borrar, quitar, suprimir, descartar, no guardar, restablecer, vaciar papelera, vaciar la papelera, vaciar carrito, vaciar el carrito, mover a la papelera, trasladar a la papelera, cancelar pedido, cancelar el pedido, cancelar mi pedido, cancelar suscripción, cancelar la suscripción, cancelar reserva, cancelar la reserva, cerrar cuenta, cerrar mi cuenta, dar de baja, darse de baja, desactivar cuenta, desactivar la cuenta, sobrescribir, =reemplazar, =sustituir, elimine, elimínelo, despublicar, anular publicación, =revocar, eliminación de cuenta, confirmar eliminación, revocar invitación, cancelar invitación, restablece, desechar"),
        (.send, "enviar, invitar, envíe"),
        (.post, "publicar, postear, tuitear, twittear, comentar, =responder, compartir ahora, =comentario, publique, confirmar publicación"),
        (.submit, "=confirmar, entregar, =presentar, presentar solicitud, terminar intento, finalizar intento, =postularme, =postularse, =fusionar"),
        (.sign, "firmar, acepto, aceptar y, aceptar términos, aceptar los términos, aceptar invitación, aceptar la invitación, estoy de acuerdo, aprobar, autorizar, permitir"),
        (.install, "instalar, desinstalar"),
        (.end, "cerrar sesión, cerrar la sesión, finalizar sesión, desconectarse, =apagar, apagar ahora, apagar equipo, apagar el equipo, apagar ordenador, apagar el ordenador, apagar computadora, apagar la computadora, apagar mac, apagar el mac, reiniciar, terminar sesión, salir de todas, salir de la cuenta"),
        (.leave, "=salir, forzar salida"),

        // Portuguese
        (.pay, "compre agora, fazer pedido, finalizar encomenda, concluir compra, concluir pedido, fechar pedido, confirmar pagamento, confirmar encomenda, efetuar pagamento, realizar pagamento, ir para o pagamento, continuar para o pagamento, encomendar, ir para o caixa, =assinar, assinar agora, assine já, assine agora, subscrever, doe agora, =sacar, recarregar saldo, teste grátis, teste gratuito, experimentar grátis, =alugar, dar lance, =contratar, contratar agora, pague agora, compre, confirme o pagamento, reserve agora, agende agora, agendar agora, fechamento do pedido, fazer encomenda, efetuar pedido, efetuar compra, prosseguir com pedido, prosseguir para a compra, =doar, doar agora, fazer doação, período experimental, =reembolsar, fazer pix, fazer um pix"),
        (.delete, "excluir, apagar, remover, deletar, não salvar, não guardar, redefinir, esvaziar lixeira, esvaziar a lixeira, esvaziar o lixo, esvaziar carrinho, mover para o lixo, mover para a lixeira, colocar no lixo, cancelar o pedido, cancelar assinatura, cancelar a assinatura, cancelar encomenda, encerrar conta, encerrar minha conta, fechar conta, desativar conta, desativar a conta, sobrescrever, =substituir, desativar minha conta, desativar a minha conta, cancelar a encomenda, cancele o pedido, despublicar, =revogar, remoção da conta, remoção de conta, exclua, apague, remova, resetar, reconfigurar senha, repor a senha, reinicializar senha, confirmar exclusão, confirmar eliminação, cancelar alterações, cancelar convite, cancelar subscrição, repor palavra-passe, repor a palavra-passe, repor senha, reponha"),
        (.send, "convidar, envie"),
        (.post, "postar, tuitar, compartilhar agora, partilhar agora, =comentário, confirmar publicação"),
        (.submit, "submeter, =candidatar-se, =candidatar-me, =mesclar"),
        (.sign, "aceito, aceitar e, aceitar termos, aceitar os termos, aceitar convite, concordo, concordar e, =concordar, assinar documento, assinar contrato, aprovar"),
        (.end, "=sair, sair da conta, terminar sessão, encerrar sessão, finalizar sessão, =desligar, =desconectar, =deslogar, desligar o computador, sair de todas"),
        (.leave, "=encerrar, forçar saída, forçar encerrar"),

        // Italian
        (.pay, "acquista, acquistare, compra ora, compra subito, compra adesso, paga, =pagare, paga ora, ordina ora, ordina adesso, effettua ordine, effettua l'ordine, conferma ordine, conferma l'ordine, completa ordine, completa l'ordine, completa acquisto, completa l'acquisto, conferma acquisto, conferma l'acquisto, conferma pagamento, conferma il pagamento, effettua pagamento, effettua il pagamento, procedi al pagamento, vai al pagamento, procedi all'acquisto, procedi all'ordine, vai alla cassa, =abbonati, abbonati ora, sottoscrivi, dona, =donare, =prenota, prenota ora, conferma prenotazione, conferma la prenotazione, trasferisci, effettua bonifico, prova gratuita, prova gratis, =noleggia, rinnova, preordina, =cassa, =pagamento, completamento ordine, =rimborsa"),
        (.delete, "elimina, eliminare, cancella, cancellare, rimuovi, rimuovere, scarta, non salvare, non registrare, reimposta, svuota cestino, svuota il cestino, svuota carrello, svuota il carrello, sposta nel cestino, metti nel cestino, annulla ordine, annulla l'ordine, annulla abbonamento, annulla l'abbonamento, annulla prenotazione, annulla la prenotazione, disdici, chiudi account, chiudi l'account, disattiva account, disattiva l'account, sovrascrivi, =sostituisci, annulla pubblicazione, annulla la pubblicazione, =revoca, rimozione account, eliminazione account, eliminalo, eliminala, conferma l'eliminazione, conferma eliminazione, annulla le modifiche, revoca invito, revoca l'invito, =resetta, resetta la password, scartare, vuota cestino, vuota il cestino"),
        (.send, "invia, inviare, spedisci, invita"),
        (.post, "^pubblica, pubblicare, twitta, commenta, =rispondi, condividi ora, =commento, =pubblicare, conferma la pubblicazione"),
        (.submit, "=conferma, =consegna, candidati ora, =unisci, =inoltra"),
        (.sign, "=firma, firma ora, firma documento, firma il documento, accetto, accetta e, accetta termini, accetta i termini, accetta invito, accetta l'invito, acconsento, sono d'accordo, approva, autorizza, consenti, permetti"),
        (.install, "installa, disinstalla"),
        (.end, "=esci, esci dall'account, disconnetti, disconnettiti, =spegni, spegni ora, spegni adesso, spegni il mac, spegni mac, spegni il computer, spegni computer, riavvia, =arresta, arresta tutto, disconnessione"),
        (.leave, "uscita forzata, forza uscita"),

        // Dutch
        (.pay, "kopen, =koop, koop nu, betalen, =betaal, betaal nu, =bestel, bestel nu, bestelling plaatsen, bestelling bevestigen, bestelling afronden, plaats bestelling, naar de kassa, naar kassa, aankoop voltooien, aankoop bevestigen, afrekenen, abonneren, abonneer, doneren, doneer, nu boeken, boek nu, =boek, boeking bevestigen, =reserveren, reserveer, nu reserveren, overmaken, opwaarderen, gratis proberen, gratis proefperiode, =huren, =verlengen, bod plaatsen, plaats bod, betaling bevestigen, betaling voltooien, =kassa, =terugbetalen"),
        (.delete, "verwijderen, verwijder, wissen, =wis, wis alles, niet bewaren, niet opslaan, opnieuw instellen, prullenmand legen, leeg prullenmand, naar prullenmand, bestelling annuleren, annuleer bestelling, abonnement opzeggen, =opzeggen, abonnement annuleren, account sluiten, account deactiveren, overschrijven, =vervangen, =vervang, weggooien, annuleer de bestelling, =intrekken, accountverwijdering, =herstel, =herstellen, wachtwoord herstellen, wachtwoord resetten, publicatie intrekken, bevestig verwijdering, wijzigingen verwerpen, wijzigingen ongedaan maken, prullenbak legen, naar prullenbak, uitnodiging intrekken, =resetten, overschrijf, bewaar niet"),
        (.send, "verzenden, versturen, verstuur, stuur, sturen, uitnodigen, =verzend, verzend bericht, verzend nu, nodig uit"),
        (.post, "=plaatsen, bericht plaatsen, plaats bericht, reactie plaatsen, plaats reactie, publiceren, publiceer, =reageren, =beantwoorden, nu delen, =reactie, =opmerking, opmerking plaatsen, =reageer, =antwoord"),
        (.submit, "indienen, inleveren, =bevestigen, =bevestig, insturen, nu solliciteren, =solliciteer, dien in, =samenvoegen"),
        (.sign, "ondertekenen, onderteken, ga akkoord, =akkoord, akkoord en, accepteren en, accepteer en, ik accepteer, uitnodiging accepteren, goedkeuren, keur goed, autoriseren, toestaan, sta toe, authoriseren, authorizeren"),
        (.install, "installeren, installeer, deïnstalleren"),
        (.end, "uitloggen, afmelden, log uit, meld af, zet uit, herstart, opnieuw opstarten, herstarten"),
        (.leave, "forceer stop, =afsluiten"),

        // Swedish
        (.pay, "^köp, köpa, betala, beställ, beställa, lägg beställning, slutför beställning, slutför köp, slutför köpet, bekräfta köp, bekräfta beställning, bekräfta betalning, genomför köp, till kassan, gå till betalning, fortsätt till betalning, prenumerera, donera, =boka, boka nu, bekräfta bokning, =reservera, reservera nu, överför, sätt in pengar, prova gratis, testa gratis, =hyr, lägg bud, förnya, förhandsboka, slutför bokningen, slutför bokning, =kassan, =kassa, =återbetala"),
        (.delete, "ta bort, radera, släng, kasta, spara inte, =återställ, töm papperskorgen, töm papperskorg, töm varukorg, töm varukorgen, flytta till papperskorgen, lägg i papperskorgen, avbeställ, avbryt beställning, avsluta prenumeration, avbryt prenumeration, säg upp, stäng konto, avsluta konto, inaktivera konto, skriv över, =ersätt, rensa all data, avpublicera, avbryt ordern, =återkalla, avbryt bokning, borttagning av konto, kassera, återställ lösenord, bekräfta radering, ignorera ändringar, återkalla inbjudan, släng ändringar"),
        (.send, "skicka, sänd, bjud in, bjuda in"),
        (.post, "publicera, posta, twittra, kommentera, =svara, dela nu, lägg upp, =kommentar, lägg till kommentar, bekräfta publicering"),
        (.submit, "lämna in, =bekräfta, ansök nu, =ansök, =sammanfoga"),
        (.sign, "signera, skriv under, jag godkänner, godkänn och, =godkänn, jag accepterar, acceptera och, acceptera villkoren, acceptera inbjudan, jag samtycker, tillåt, auktorisera"),
        (.install, "installera, avinstallera"),
        (.end, "logga ut, =stäng av, stäng av nu, stäng av datorn, stäng av mac, starta om"),
        (.leave, "=avsluta, tvångsavsluta"),

        // Danish
        (.pay, "^køb, betal, bestil, afgiv ordre, afgiv bestilling, gennemfør køb, gennemfør ordre, gennemfør bestilling, bekræft køb, bekræft ordre, bekræft bestilling, bekræft betaling, til kassen, gå til betaling, fortsæt til betaling, abonner, tegn abonnement, doner, book nu, =reserver, reserver nu, overfør, prøv gratis, gratis prøveperiode, =lej, afgiv bud, forny, forudbestil, =kassen, placér ordre, læg ordre, =refunder"),
        (.delete, "slet, fjern, kassér, arkiver ikke, gem ikke, nulstil, tøm papirkurv, tøm papirkurven, flyt til papirkurv, flyt til papirkurven, læg i papirkurv, læg i papirkurven, annuller ordre, annuller bestilling, annuller abonnement, opsig, luk konto, deaktiver konto, overskriv, =erstat, afpublicer, fjernelse af konto, =tilbagekald, slette, bekræft sletning, tilbagekald invitation, kassér ændringer, tøm skraldespanden"),
        (.send, "inviter"),
        (.post, "udgiv, offentliggør, slå op, kommenter, =svar, del nu, =kommentar, tilføj kommentar, bekræft offentliggørelse"),
        (.submit, "indsend, aflever, =bekræft, ansøg nu, =flet"),
        (.sign, "underskriv, jeg accepterer, accepter og, accepter vilkår, accepter vilkårene, accepter invitation, jeg er enig, =enig, godkend, tillad, autoriser"),
        (.install, "installer, afinstaller"),
        (.end, "log ud, log af, luk ned, genstart, logud, =sluk, sluk computeren"),
        (.leave, "=afslut, tving til at slutte, =slut"),

        // Norwegian
        (.pay, "^kjøp, bestill, legg inn bestilling, fullfør bestilling, fullfør kjøp, fullfør kjøpet, bekreft kjøp, bekreft bestilling, bekreft betaling, gå til betaling, fortsett til betaling, reserver nå, bekreft reservasjon, prøv gratis, =lei, legg inn bud, forhåndsbestill, bekreft betalingen, bindende bestilling, =kassen"),
        (.delete, "slett, forkast, ikke arkiver, ikke lagre, nullstill, tilbakestill, tøm papirkurv, flytt til papirkurv, flytt til papirkurven, legg i papirkurv, legg i papirkurven, avbestill, kanseller bestilling, avbryt bestilling, avslutt abonnement, si opp, lukk konto, skriv over, =erstatt, avpubliser, avbryt bestillingen, =tilbakekall, slette, kontofjerning, bekreft sletting, tilbakekall invitasjon, avbryt abonnement, tøm søppelkassen, =kast, forkast endringer"),
        (.post, "publiser, legg ut, del nå, legg til kommentar, =innlegg, legg til svar, bekreft publisering, publisere"),
        (.submit, "=lever, =bekreft"),
        (.sign, "jeg godtar, godta og, godta vilkår, godta vilkårene, godta invitasjon, jeg samtykker, godkjenn, tillat"),
        (.install, "avinstaller"),
        (.end, "logg ut, logg av, =slå av, slå av nå, slå av maskinen, slå av datamaskinen, slå av mac, omstart, start på nytt, utlogging"),
        (.leave, "=avslutt, tving avslutning"),

        // Finnish
        (.pay, "osta, maksa, ^tilaa, vahvista tilaus, tee tilaus, viimeistele tilaus, vahvista maksu, vahvista osto, siirry kassalle, kassalle, siirry maksamaan, jatka maksamaan, lahjoita, =varaa, varaa nyt, vahvista varaus, siirrä rahaa, kokeile ilmaiseksi, kokeile maksutta, ilmainen kokeilu, =vuokraa, tee tarjous, ennakkotilaa, =kassa, =maksamaan, vahvista maksutapahtuma, =hyvitä"),
        (.delete, "poista, hylkää, =tyhjennä, tyhjennä roskakori, tyhjennä ostoskori, siirrä roskakoriin, älä tallenna, älä säilytä, nollaa, peruuta tilaus, peru tilaus, peruuta varaus, irtisano, sulje tili, ylikirjoita, =korvaa, peruuta tilauksesi, tilin poistaminen, käyttäjätilin poistaminen, =peru julkaisu, hylkää muutokset, peru kutsu, peruuta kutsu"),
        (.send, "lähetä, kutsu"),
        (.post, "julkaise, twiittaa, kommentoi, =vastaa, jaa nyt, =kommentti, lisää kommentti"),
        (.submit, "=vahvista, =palauta, =toimita, =varmista, =yhdistä"),
        (.sign, "allekirjoita, =hyväksy, hyväksyn, hyväksy ja, hyväksy ehdot, hyväksy kutsu, salli, valtuuta"),
        (.install, "asenna"),
        (.end, "kirjaudu ulos, =sammuta, sammuta nyt, sammuta tietokone, sammuta mac, käynnistä uudelleen, käynnistä palvelin uudelleen"),
        (.leave, "=lopeta, pakota lopettamaan"),

        // Polish
        (.pay, "kup, kupuję, zapłać, płacę, zamów, zamawiam, złóż zamówienie, potwierdź zamówienie, potwierdź zakup, potwierdź płatność, dokonaj płatności, przejdź do płatności, przejdź do kasy, do kasy, subskrybuj, wykup, wesprzyj, przekaż darowiznę, =wpłać, zarezerwuj, =rezerwuj, potwierdź rezerwację, przelej, wykonaj przelew, doładuj, wypłać, wypróbuj za darmo, wypróbuj bezpłatnie, rozpocznij okres próbny, =wynajmij, licytuj, odnów, opłać, kupić, zapłacić, realizuj zamówienie, =kasa, =ulepsz, =zwróć środki"),
        (.delete, "usuń, skasuj, wyczyść wszystko, wyczyść historię, wyczyść dane, opróżnij kosz, przenieś do kosza, wrzuć do kosza, nie zachowuj, nie zapisuj, odrzuć zmiany, zresetuj, anuluj zamówienie, anuluj subskrypcję, anuluj rezerwację, zrezygnuj z subskrypcji, zamknij konto, dezaktywuj konto, nadpisz, =zastąp, =zamień, usunąć, usunięcie konta, resetuj, cofnij publikację, cofnij dostęp, wyczyść wszystkie dane, anuluj zaproszenie, cofnij zaproszenie, odłącz konto, potwierdź usunięcie"),
        (.send, "wyślij, wysłać, zaproś, zapraszanie"),
        (.post, "opublikuj, publikuj, skomentuj, dodaj komentarz, =odpowiedz, udostępnij teraz, =komentarz, dodaj odpowiedź, potwierdź publikację"),
        (.submit, "=potwierdź, =prześlij, =oddaj, złóż wniosek, złóż podanie, =aplikuj, aplikuj teraz, =połącz, =scal"),
        (.sign, "podpisz, zgadzam się, akceptuję, akceptuj i, zaakceptuj i, wyrażam zgodę, zatwierdź, autoryzuj, zezwól, =pozwól, przyjmij zaproszenie, zaakceptuj zaproszenie, =pozwalaj"),
        (.install, "zainstaluj, instaluj, odinstaluj"),
        (.end, "wyloguj, uruchom ponownie, wyłącz komputer, zrestartuj, =wyłącz"),
        (.leave, "=zakończ, wymuś koniec"),

        // Czech
        (.pay, "koupit, zaplatit, objednat, dokončit objednávku, potvrdit objednávku, potvrdit platbu, dokončit nákup, dokončit platbu, k pokladně, přejít k platbě, pokračovat k platbě, předplatit, přispět, darovat, rezervovat, potvrdit rezervaci, převést peníze, dobít kredit, vybrat peníze, vyzkoušet zdarma, zkusit zdarma, pronajmout, přihodit, obnovit předplatné, předobjednat, zaplaťte, závazná objednávka, =pokladna, k platbě, zadat objednávku, =odebírat"),
        (.delete, "smazat, odstranit, vymazat, odebrat, zahodit, neukládat, vysypat koš, vyprázdnit koš, přesunout do koše, zrušit objednávku, zrušit předplatné, zrušit rezervaci, zrušit účet, deaktivovat účet, uzavřít účet, přepsat, =nahradit, resetovat, =odvolat, zrušit zveřejnění, zrušení objednávky, odstranění účtu, vyřadit, obnovit heslo, zrušit publikaci, zrušit pozvánku, potvrdit smazání, potvrdit odstranění, zrušit publikování, zahodit změny"),
        (.send, "odeslat, poslat, pozvat, zvát"),
        (.post, "publikovat, zveřejnit, přidat komentář, okomentovat, =komentovat, =odpovědět, sdílet nyní, přidat příspěvek, =komentář, potvrdit publikování"),
        (.submit, "=potvrdit, odevzdat, podat žádost, =sloučit"),
        (.sign, "podepsat, souhlasím, přijmout a, přijmout podmínky, přijmout pozvání, schválit, autorizovat, povolit, přijmout pozvánku"),
        (.install, "nainstalovat, instalovat, odinstalovat"),
        (.end, "odhlásit, vypnout počítač, restartovat, =odhlášení, =vypnout"),
        (.leave, "=ukončit, vynutit ukončení"),

        // Slovak
        (.pay, "kúpiť, zaplatiť, objednať, dokončiť objednávku, potvrdiť objednávku, potvrdiť platbu, dokončiť nákup, k pokladni, do pokladne, prejsť na platbu, pokračovať k platbe, predplatiť, prispieť, darovať, rezervovať, potvrdiť rezerváciu, dobiť kredit, vyskúšať zadarmo, vyskúšať bezplatne, prenajať, obnoviť predplatné, predobjednať, zaplaťte, =pokladňa, rezervujte, zadať objednávku, potvrdenie platby"),
        (.delete, "zmazať, odstrániť, vymazať, odobrať, zahodiť, neukladať, neuložiť, vyprázdniť kôš, vysypať kôš, presunúť do koša, zrušiť objednávku, zrušiť predplatné, zrušiť rezerváciu, zrušiť účet, deaktivovať účet, prepísať, =nahradiť, resetovať, zrušenie objednávky, zrušte objednávku, odstránenie účtu, odstránenie, =odvolať, odpublikovať, nezverejniť, zrušiť pozvanie, zmazanie, potvrdiť zmazanie, zrušiť publikovanie, zahodiť zmeny"),
        (.send, "odoslať, poslať, pozvať, odoslanie, odošli"),
        (.post, "publikovať, zverejniť, uverejniť, pridať komentár, =komentovať, =odpovedať, zdieľať teraz, pridať príspevok, =komentár, potvrdiť publikovanie"),
        (.submit, "=potvrdiť, odovzdať, podať žiadosť, =zlúčiť"),
        (.sign, "podpísať, súhlasím, prijať a, prijať podmienky, prijať pozvanie, schváliť, autorizovať, povoliť"),
        (.install, "nainštalovať, inštalovať, odinštalovať"),
        (.end, "odhlásiť, vypnúť počítač, reštartovať, =odhlásenie, =vypnúť"),
        (.leave, "=ukončiť, vynútiť ukončenie"),

        // Hungarian
        (.pay, "=vásárlás, vásárlás most, megveszem, megvásárol, megvásárlás, =vétel, =fizetés, fizetek, kifizetés, tovább a fizetéshez, tovább a pénztárhoz, pénztárhoz, =pénztár, =megrendelés, megrendelem, =megrendel, megrendelés véglegesítése, rendelés leadása, rendelés véglegesítése, rendelés megerősítése, =rendelés, fizetési kötelezettséggel, =előfizetés, előfizetek, =adományozás, =foglalás, foglalás véglegesítése, foglalás megerősítése, lefoglalom, =utalás, utalás indítása, egyenleg feltöltése, ingyenes próba, =licitálás, előrendelés, =megújítás, fizetés megerősítése, fizetés véglegesítése, rendelés kifizetése, kasszához, =kassza, =feliratkozás, próbaverzió, fizetés kártyával"),
        (.delete, "törlés, töröl, törli, eltávolítás, eltávolít, elvetés, elvet, ne mentse, mentés nélkül, kuka ürítése, lomtár ürítése, kukába, lomtárba, =visszaállítás, rendelés lemondása, előfizetés lemondása, foglalás lemondása, =lemondás, fiók megszüntetése, fiók bezárása, =csere, törlése, törlöm, eltávolítása, fiók felfüggesztése, fiókeltávolítás, jelszó visszaállítása, lemondom, =felülírás, elvetése, meghívó visszavonása"),
        (.send, "küldés, elküldés, elküld, küld, meghívás, meghív, küldése, elküldése, elküldöm, meghívása"),
        (.post, "közzététel, posztol, publikálás, =hozzászólás, =válasz, =megjegyzés, közzététele, közzéteszem"),
        (.submit, "beküldés, benyújtás, =megerősítés, beküldése, =egyesítés"),
        (.sign, "=aláírás, aláír, aláírom, elfogadom, elfogadás és, egyetértek, hozzájárulok, jóváhagyás, jóváhagy, =engedélyezés, engedélyez, meghívás elfogadása"),
        (.install, "telepítés, telepít"),
        (.end, "kijelentkezés, kijelentkezik, =kilépés, =leállítás, újraindítás"),
        (.leave, "kényszerített kilépés"),

        // Romanian
        (.pay, "cumpără, cumpăr, plătește, finalizează plata, continuă la plată, către plată, mergi la plată, spre plată, =comandă, comandă acum, plasează comanda, finalizează comanda, confirmă comanda, confirmă plata, confirmă achiziția, finalizează achiziția, abonează-te, mă abonez, donează, =rezervă, rezervă acum, confirmă rezervarea, transferă, alimentează contul, retrage, încearcă gratuit, închiriază, licitează, reînnoiește, plătiți, cumpărați, confirmați plata, perioada de probă, perioadă de probă, =rambursează"),
        (.delete, "șterge, ștergeți, ștergere, elimină, eliminați, eliminare, înlătură, renunță la modificări, nu salva, resetează, golește coșul, mută în coș, mută la gunoi, mutați în coșul de gunoi, anulează comanda, anulează abonamentul, anulează rezervarea, închide contul, dezactivează contul, suprascrie, =înlocuiește, anulați comanda, ștergerea, anulează publicarea, =revocă, renunță la modificările, revocă invitația, =resetați, dezpublicare, =anulați modificările"),
        (.send, "trimite, trimiteți, =trimitere, expediază, invită, invitați"),
        (.post, "^publică, publicați, postează, comentează, =răspunde, adaugă comentariu, distribuie acum, =comentariu, da publică, publicare comentariu, confirmați publicarea"),
        (.submit, "=confirmă, =confirmare, =predă, =depune, aplică acum, =îmbină, =confirmați"),
        (.sign, "semnează, sunt de acord, accept și, acceptă și, acceptă termenii, acceptă invitația, aprobă, autorizează, permite, permiteți, acceptă invitație"),
        (.install, "instalează, instalați, dezinstalează, dezinstalați"),
        (.end, "deconectare, deconectează-te, deconectați-vă, ieși din cont, închide computerul, oprește computerul, repornește, reporniți"),
        (.leave, "=ieșire"),

        // Turkish
        (.pay, "satın al, hemen al, şimdi al, =al, =öde, şimdi öde, ödeme yap, ödemeyi tamamla, ödemeyi onayla, ödemeye geç, ödemeye devam et, sipariş ver, siparişi ver, siparişi tamamla, siparişi onayla, siparişi bitir, alışverişi tamamla, abone ol, aboneliği başlat, bağış yap, bağışla, rezervasyon yap, rezervasyonu onayla, rezervasyonu tamamla, transfer et, havale yap, bakiye yükle, para yatır, para çek, ücretsiz dene, ücretsiz deneyin, ücretsiz deneme, kirala, teklif ver, aboneliği yenile, sepeti onayla, ödemeye git, ödemeyi yap, ödeme ile devam, =iade et"),
        (.delete, "sil, kaldır, çöp sepetine taşı, çöp kutusuna taşı, çöpe at, çöp sepetini boşalt, çöp kutusunu boşalt, değişiklikleri at, sıfırla, siparişi iptal et, aboneliği iptal et, rezervasyonu iptal et, hesabı kapat, hesabı devre dışı bırak, üzerine yaz, silme, silmek, siparişi iptal edin, yayından kaldır, =kaydetme, değişiklikleri iptal et, daveti iptal et, silmeyi onayla, çöpü boşalt"),
        (.send, "gönder, gönderin, yolla, davet et, gönderme, göndermek, davet edin"),
        (.post, "yayınla, yayımla, yorum yap, yorum ekle, =yanıtla, =cevapla, tweetle, şimdi paylaş, hemen paylaş, =yorum, =cevap, =yanıt"),
        (.submit, "teslim et, =onayla, =başvur, hemen başvur, =birleştir, =birleştirme"),
        (.sign, "imzala, kabul ediyorum, kabul et ve, şartları kabul et, koşulları kabul et, daveti kabul et, onaylıyorum, yetkilendir, izin ver"),
        (.install, "=yükle, =kur, uygulamayı yükle"),
        (.end, "oturumu kapat, çıkış yap, =çıkış, yeniden başlat, bilgisayarı kapat, çıkış yapmak, =sistemi kapat"),
        (.leave, "=çık, çıkmaya zorla"),

        // Greek
        (.pay, "=αγορά, αγορά τώρα, αγοράστε, αγόρασε, =πληρωμή, πληρωμή τώρα, πληρώστε, πλήρωσε, ολοκλήρωση πληρωμής, επιβεβαίωση πληρωμής, ολοκλήρωση παραγγελίας, επιβεβαίωση παραγγελίας, ολοκλήρωση αγοράς, επιβεβαίωση αγοράς, παραγγελία τώρα, παραγγείλετε, παράγγειλε, =ταμείο, στο ταμείο, στην πληρωμή, έναρξη συνδρομής, =δωρεά, κάντε δωρεά, κάνε δωρεά, =κράτηση, κράτηση τώρα, κάντε κράτηση, επιβεβαίωση κράτησης, ολοκλήρωση κράτησης, μεταφορά χρημάτων, δωρεάν δοκιμή, δοκιμάστε δωρεάν, =ενοικίαση, ανανέωση συνδρομής, κάντε παραγγελία, πληρωμή παραγγελίας, =αναβάθμιση, δωρεάν δοκιμής, πληρωμή με"),
        (.delete, "διαγραφή, διαγράψτε, διάγραψε, αφαίρεση, αφαιρέστε, κατάργηση, απόρριψη αλλαγών, χωρίς αποθήκευση, να μην αποθηκευτεί, =επαναφορά, άδειασμα κάδου, εκκαθάριση κάδου, στον κάδο, ακύρωση παραγγελίας, ακύρωση συνδρομής, ακύρωση κράτησης, κλείσιμο λογαριασμού, απενεργοποίηση λογαριασμού, =αντικατάσταση, ακυρώστε την παραγγελία, κατάργησης λογαριασμού, διαγραφής λογαριασμού, =ανάκληση, να διαγραφεί, αποέκδοση, εκκαθάριση δεδομένων, εκκαθάριση όλων, διαγράφω, απομάκρυνση, επιβεβαίωση διαγραφής, ακύρωση αλλαγών, ανάκληση πρόσκλησης"),
        (.send, "αποστολή, στείλτε, στείλε, =πρόσκληση, προσκαλέστε, προσκάλεσε, ^πρόσκληση"),
        (.post, "δημοσίευση, δημοσιεύστε, =ανάρτηση, σχολιάστε, προσθήκη σχολίου, =απάντηση, =σχόλιο"),
        (.submit, "υποβολή, =επιβεβαίωση, =παράδοση, =συγχώνευση"),
        (.sign, "=υπογραφή, υπογράψτε, συμφωνώ, αποδέχομαι, αποδοχή και, αποδοχή όρων, αποδοχή πρόσκλησης, έγκριση, εξουσιοδότηση, επιτρέπω, επιτρέψτε, =να επιτρέπεται"),
        (.install, "εγκατάσταση, απεγκατάσταση"),
        (.end, "αποσύνδεση, τερματισμός λειτουργίας, επανεκκίνηση"),
        (.leave, "=έξοδος, =τερματισμός, αναγκαστικός τερματισμός"),

        // Russian
        (.pay, "купить, оплатить, к оплате, оформить заказ, подтвердить заказ, сделать заказ, заказать, завершить покупку, подтвердить покупку, подтвердить оплату, подтвердить платёж, подписаться, оформить подписку, пожертвовать, забронировать, =бронировать, подтвердить бронирование, перевести деньги, пополнить, вывести средства, попробовать бесплатно, начать пробный период, =арендовать, сделать ставку, продлить подписку, =продлить, предзаказ, заплатить, =оплата, =оформить, оформлению заказа, перейти к оформлению, создать заказ, разместить заказ, =улучшить, пробный период, вернуть средства, вернуть деньги"),
        (.delete, "удалить, стереть, не сохранять, отменить заказ, отменить подписку, отменить бронирование, =сбросить, сбросить настройки, очистить корзину, очистить историю, очистить всё, переместить в корзину, закрыть аккаунт, деактивировать, перезаписать, =заменить, =убрать, удаление, удаления учётной записи, отменить публикацию, =сброс, =отозвать, отозвать доступ, отменить изменения, отбросить изменения, отменить приглашение, отозвать приглашение"),
        (.send, "отправить, послать, выслать, пригласить"),
        (.post, "опубликовать, запостить, =разместить, разместить объявление, прокомментировать, =комментировать, добавить комментарий, =ответить, начать трансляцию, =комментарий, оставить комментарий, публиковать, подтвердить публикацию"),
        (.submit, "=подтвердить, =сдать, подать заявку, подать заявление, завершить тест, завершить попытку, откликнуться, =объединить, =слить"),
        (.sign, "подписать, согласен, согласна, принимаю, принять и, принять условия, принять приглашение, одобрить, авторизовать, разрешить, =утвердить, согласиться"),
        (.install, "=установить, установить сейчас, установить приложение, установить обновление, установка расширения, деинсталлировать"),
        (.end, "=выйти, выйти из аккаунта, выйти из системы, выйти из учётной записи, завершить сеанс, выключить компьютер, перезапустить, =выход, =перезагрузить, перезагрузить компьютер, перезагрузить mac, завершить работу, выйти из всех, =выключить"),
        (.leave, "=завершить, завершить принудительно"),

        // Ukrainian
        (.pay, "купити, придбати, оплатити, сплатити, до оплати, оформити замовлення, підтвердити замовлення, зробити замовлення, замовити, завершити покупку, підтвердити покупку, підтвердити оплату, підтвердити платіж, підписатися, оформити підписку, пожертвувати, забронювати, =бронювати, підтвердити бронювання, переказати, поповнити, вивести кошти, спробувати безкоштовно, =орендувати, зробити ставку, =подовжити, подовжити підписку, заплатити, =оплата, =оформити, =оформлення, оформлення замовлення, підписатись, розмістити замовлення, створити замовлення, пробний період, повернути кошти"),
        (.delete, "видалити, вилучити, стерти, не зберігати, скасувати замовлення, скасувати підписку, скасувати бронювання, =скинути, очистити кошик, спорожнити кошик, очистити смітник, спорожнити смітник, перемістити в кошик, перемістити до кошика, перемістити в смітник, перемістити у смітник, очистити історію, закрити обліковий запис, деактивувати, перезаписати, =замінити, =прибрати, вилучення облікового запису, видалення, зняти з публікації, =відкликати, очистити всі дані, очистити все, скасувати зміни, відкинути зміни, скинути пароль, =скидання, скасувати запрошення, скасувати публікацію"),
        (.send, "надіслати, відправити, послати, запросити"),
        (.post, "опублікувати, =розмістити, прокоментувати, =коментувати, додати коментар, =відповісти, =коментар, залишити коментар, підтвердити публікацію"),
        (.submit, "=підтвердити, =здати, =подати, подати заявку, =об'єднати, =злити, підтвердити зміни"),
        (.sign, "підписати, погоджуюсь, погоджуюся, прийняти та, прийняти і, прийняти умови, прийняти запрошення, схвалити, авторизувати, дозволити, =затвердити"),
        (.install, "=встановити, інсталювати, встановити зараз, встановити програму, =установити, встановити розширення"),
        (.end, "=вийти, вийти з облікового запису, вийти з системи, завершити сеанс, вимкнути комп'ютер, перезапустити, =вихід, =перезавантажити, перезавантажити комп'ютер, перезавантажити mac, завершити роботу, вийти з усіх, =вимкнути"),
        (.leave, "=завершити, примусово завершити"),

        // Croatian and Slovenian
        (.pay, "kupi, kupite, kupiti, platite, platiti, naruči, naručite, potvrdi narudžbu, potvrdi kupnju, potvrdi plaćanje, dovrši kupnju, dovrši narudžbu, završi kupnju, završi narudžbu, na plaćanje, na blagajnu, pretplati se, pretplatite se, doniraj, donirajte, rezerviraj, rezervirajte, potvrdi rezervaciju, prenesi novac, nadoplati, isprobaj besplatno, isprobajte besplatno, unajmi, obnovi pretplatu, =nakup, zaključi nakup, oddaj naročilo, potrdi naročilo, potrdi nakup, potrdi plačilo, plačaj, plačajte, naroči, naročite, na blagajno, na plačilo, potrdi rezervacijo, preizkusi brezplačno, nakaži, =plati, plati sada, plati odmah, plati karticom, =naplata, u naplatu, s naplatom, na naplatu, =blagajna, podnesite narudžbu, pošaljite narudžbu, probno razdoblje, =refundiraj"),
        (.delete, "obriši, izbriši, izbrisati, obrisati, ukloni, ukloniti, =odbaci, odbaci promjene, nemoj spremiti, ne spremaj, isprazni smeće, isprazni koš, isprazni košaricu, premjesti u smeće, premjesti u koš, premjesti u otpad, resetiraj, otkaži narudžbu, otkaži pretplatu, otkaži rezervaciju, zatvori račun, deaktiviraj račun, prebriši, =zamijeni, odstrani, odstranite, zavrzi, ne shrani, izprazni koš, premakni v koš, ponastavi, prekliči naročilo, prekliči naročnino, prekliči rezervacijo, zapri račun, prepiši, =zamenjaj, uklanjanje računa, brisanje računa, =opozovi, =prekliči objavo, potvrdi brisanje, odbaci izmjene, opozovi pozivnicu, ponovno postavi, poništi objavu, razveljavi objavo, resetirajte, prebaci u smeće"),
        (.send, "pošalji, pošaljite, poslati, pozovi, pozovite, pošlji, pošljite, povabi, povabite"),
        (.post, "objavi, objavite, komentiraj, dodaj komentar, =odgovori, podijeli sada, =komentar, objaviti, potvrdi objavu"),
        (.submit, "=potvrdi, =predaj, =podnesi, =potrdi, =oddaj, =predloži, =spoji, =združi, oddaj v, =potvrda, =sjedini"),
        (.sign, "potpiši, potpišite, slažem se, prihvaćam, prihvati i, prihvati uvjete, prihvati poziv, odobri, dopusti, dozvoli, podpiši, strinjam se, sprejmi in, sprejmi pogoje, sprejmi povabilo, dovoli, pooblasti, prihvati pozivnicu, autoriziraj, avtoriziraj, =ovlasti"),
        (.install, "instaliraj, instalirajte, deinstaliraj, =namesti, namestite"),
        (.end, "=odjava, odjavi se, odjavite se, isključi računalo, ponovno pokreni, ponovno pokretanje, izklopi računalnik, znova zaženi, ponovno zaženi, =odjavi, =isključi"),
        (.leave, "=izlaz, prisilno zatvori, =izhod, vsili izhod"),

        // Catalan
        (.pay, "compra ara, paga ara, fes la comanda, fer la comanda, realitza la comanda, confirma la comanda, confirmar la comanda, tramita la comanda, finalitza la compra, finalitzar la compra, confirma la compra, confirma el pagament, al pagament, subscriu-te, subscriure's, subscriu-m'hi, fes un donatiu, =reserva, reserva ara, confirma la reserva, transfereix, prova gratuïta, =lloga, efectuar la compra, confirmar pagament, =crea comanda, =pagament, crea la comanda, fer el pagament, fes el pagament"),
        (.delete, "suprimeix, esborra, esborrar, =treu, descarta, no desis, no ho desis, no guardis, restableix, buida la paperera, a la paperera, cancel·la la comanda, cancel·la la subscripció, cancel·la la reserva, tanca el compte, desactiva el compte, sobreescriu, =substitueix, =reemplaça, cancel·lar la comanda, =revoca, supressió del compte, restablir, anul·lar la publicació, cancel·lar la subscripció, confirma l'eliminació, revoca la invitació, revoca invitació, descarta els canvis, no desar"),
        (.send, "envia, convida, convidar"),
        (.post, "^publica, piula, =comenta, =respon, comparteix ara, =comentari, =respondre, =resposta, confirmar publicació"),
        (.submit, "=lliura, =presenta, =fusiona"),
        (.sign, "signa, signar, accepto, accepta i, accepta les condicions, accepta la invitació, d'acord amb, aprova, autoritza, permet, =permetre"),
        (.install, "instal·la, instal·lar, desinstal·la, desinstal·lar"),
        (.end, "tanca la sessió, tancar sessió, tancar la sessió, =surt, =apaga, reinicia, desconnecta, finalitzar sessió, finalitza la sessió"),

        // Indonesian and Malay
        (.pay, "beli, bayar, pesan sekarang, buat pesanan, konfirmasi pesanan, konfirmasi pembayaran, konfirmasi pembelian, selesaikan pesanan, selesaikan pembayaran, selesaikan pembelian, ke pembayaran, berlangganan, =donasi, donasi sekarang, =booking, booking sekarang, konfirmasi pemesanan, isi saldo, tarik dana, tarik saldo, coba gratis, uji coba gratis, =sewa, sewa sekarang, perpanjang, sahkan pesanan, sahkan pembayaran, sahkan pembelian, lengkapkan pesanan, lengkapkan pembelian, langgan, =derma, derma sekarang, =tempah, tempah sekarang, sahkan tempahan, pindahkan wang, tambah nilai, keluarkan wang, cuba percuma, percubaan percuma, membeli, membayar, proses pembelian, dengan pembayaran, cekout, =tingkatkan, tempatkan pesanan, =pembayaran, =refund"),
        (.delete, "hapus, buang, jangan simpan, kosongkan sampah, kosongkan tong sampah, ke sampah, ke tong sampah, batalkan pesanan, batalkan langganan, batalkan pemesanan, tutup akun, nonaktifkan akun, =atur ulang, timpa, padam, padamkan, alih keluar, batalkan tempahan, tutup akaun, nyahaktifkan akaun, tetapkan semula, tulis ganti, menghapus, membuang, penghapusan akun, tarik publikasi, setel kembali, =cabut, hapuslah, batalkan pesanan anda, keluarkan, setel ulang, batalkan undangan, batal jemputan, batalkan publikasi, kosongkan tempat sampah, menimpa"),
        (.send, "kirim, kirimkan, undang, hantar, jemput, mengirim, =jemputan"),
        (.post, "=posting, posting sekarang, terbitkan, publikasikan, =komentari, =balas, bagikan sekarang, siarkan, =siar, =ulas, kongsi sekarang, =komentar, posting komentar, konfirmasi publikasi"),
        (.submit, "=konfirmasi, =kumpulkan, serahkan, =ajukan, ajukan permohonan, lamar sekarang, =serah, =sahkan, mohon sekarang, =gabungkan"),
        (.sign, "tanda tangani, tandatangani, =tandatangan, saya setuju, saya bersetuju, =setuju, setuju dan, bersetuju dan, setujui, terima dan, terima undangan, terima jemputan, izinkan, benarkan, luluskan, otorisasi, =lulus"),
        (.install, "=pasang, pasang sekarang, instal, copot pemasangan, nyahpasang, copot"),
        (.end, "=keluar, keluar dari akun, log keluar, daftar keluar, =matikan, matikan komputer, mulai ulang, mulakan semula, hidupkan semula, matikan semua, keluar dari semua"),
        (.leave, "paksa keluar"),

        // Vietnamese
        (.pay, "chốt đơn, xác nhận đơn hàng, hoàn tất đơn hàng, đặt ngay, đặt mua, đặt chỗ, đặt xe, đặt bàn, quyên góp, dùng thử miễn phí, =nâng cấp, nâng cấp ngay, rút tiền, thuê ngay, =hoàn tiền"),
        (.delete, "gỡ bỏ, loại bỏ, không lưu, vào thùng rác, đổ sạch thùng rác, dọn sạch thùng rác, hủy đăng ký, hủy đặt phòng, hủy đặt chỗ, hủy gói, đóng tài khoản, vô hiệu hóa tài khoản, =thay thế, =đặt lại, đặt lại mật khẩu, hủy kích hoạt tài khoản, hủy xuất bản, =thu hồi, thiết lập lại, cài lại, khôi phục mật khẩu, =ghi đè, hủy thay đổi, dọn thùng rác, hủy mời, hủy lời mời"),
        (.send, "mời bạn bè, mời thành viên, mời người dùng"),
        (.post, "=đăng, đăng tin, đăng ngay, đăng lại, xuất bản, chia sẻ ngay, phát trực tiếp, =phản hồi"),
        (.submit, "ứng tuyển, =hoàn tất, =gộp"),
        (.sign, "=ký, ký tên, ký và, cho phép, ủy quyền, chấp nhận và, tôi chấp nhận, chấp nhận điều khoản, chấp nhận lời mời, =duyệt, chấp thuận, phê chuẩn"),
        (.install, "cài đặt ngay, cài đặt ứng dụng, cài ứng dụng"),
        (.leave, "=thoát, buộc thoát, thoát khỏi tài khoản"),

        // Arabic
        (.pay, "شراء, اشتر الآن, اشتري الآن, ^دفع, ادفع, =الدفع, إتمام الدفع, إلى الدفع, متابعة الدفع, تأكيد الدفع, إتمام الطلب, تأكيد الطلب, تقديم الطلب, إتمام الشراء, تأكيد الشراء, =اطلب, اطلب الآن, =اشتراك, اشترك, تبرع, =حجز, احجز, تأكيد الحجز, تحويل الأموال, سحب الأموال, إضافة رصيد, تجربة مجانية, جرب مجانا, تجديد الاشتراك, المتابعة للشراء, =أمر الدفع, =اشتري, إتمام عملية الشراء, إتمام عملية الدفع, =استرداد"),
        (.delete, "حذف, احذف, إزالة, ^مسح, تجاهل التغييرات, عدم الحفظ, إعادة تعيين, إفراغ سلة المهملات, إلى سلة المهملات, إلغاء الطلب, إلغاء الاشتراك, إلغاء الحجز, إغلاق الحساب, تعطيل الحساب, =استبدال, احذفها, أزل, إلغاء النشر, إلغاء طلبك, إعادة ضبط, =إبطال, تأكيد الحذف, تجاهل كل التغييرات, أفرغ القمامة, إفراغ القمامة, سحب الدعوة, إلغاء الدعوة"),
        (.send, "إرسال, أرسل, =دعوة, ^دعوة"),
        (.post, "نشر, انشر, تغريد, =تعليق, إضافة تعليق, =رد, =الرد, تأكيد النشر"),
        (.submit, "=تقديم, =تأكيد, =تسليم, =دمج, تقديم للمراجعة"),
        (.sign, "=توقيع, أوافق, الموافقة والمتابعة, قبول والمتابعة, قبول الشروط, قبول الدعوة, =موافقة, =سماح, السماح, تفويض, =يوافق"),
        (.install, "=تثبيت, تثبيت الآن, تثبيت التطبيق, إلغاء التثبيت, =ثبت"),
        (.end, "تسجيل الخروج, تسجيل خروج, إيقاف التشغيل, إعادة التشغيل, إعادة تشغيل, =خروج, =اخرج"),
        (.leave, "=إنهاء, فرض الإنهاء"),

        // Hebrew
        (.pay, "קנה, קנו, לקנייה, לרכישה, =רכישה, רכוש עכשיו, שלם, לתשלום, =תשלום, בצע תשלום, בצע הזמנה, ביצוע הזמנה, אשר הזמנה, אישור הזמנה, סיום הזמנה, השלם הזמנה, השלמת הזמנה, השלם רכישה, השלמת רכישה, אישור תשלום, לקופה, הזמן עכשיו, הזמינו עכשיו, תרום, לתרומה, תרמו עכשיו, ניסיון חינם, נסה בחינם, העבר כסף, העברת כסף, חידוש מנוי, אשר תשלום, לסיום קניה, לקנות, לשלם"),
        (.delete, "מחק, מחקו, מחיקה, מחיקת, הסר, הסרה, הסרת, אל תשמור, ללא שמירה, רוקן אשפה, רוקן את האשפה, העבר לאשפה, העבר לפח, =איפוס, =אפס, בטל הזמנה, ביטול הזמנה, בטל מנוי, ביטול מנוי, סגור חשבון, סגירת חשבון, השבת חשבון, =החלף, נקה את כל הנתונים, בטל את ההזמנה, להסיר, למחוק, איפוס סיסמה, ביטול פרסום, בטל את הפרסום, בטל שינויים, בטל את השינויים, השלכה, השלכת, להשליך, רוקן את הזבל, אפס סיסמה, אפס את, בטל פרסום, לדרוס, אל הפח, רוקן את הפח"),
        (.send, "שלח, שלחו, שליחה, שליחת, הזמן חברים, הזמנת משתמשים, לשלוח, =הזמנה, הזמן משתמש, הזמן משתמשים"),
        (.post, "פרסם, פרסמו, פרסום תגובה, הוסף תגובה, =השב, =הגב, שתף עכשיו, =תגובה, =תשובה, אישור פרסום"),
        (.submit, "הגש, =הגשה, =אשר, =מיזוג, =מזג, =אשרו"),
        (.sign, "חתום, =חתימה, אני מסכים, אני מסכימה, אשר והמשך, =אפשר, =התר"),
        (.install, "=התקן, =התקנה, התקן עכשיו, הסר התקנה, להתקין, התקן הרחבה"),
        (.end, "התנתק, התנתקות, =יציאה, =כיבוי, הפעלה מחדש, הפעל מחדש, כיבוי המחשב, =כבה"),
        (.leave, "=סיים, =צא"),

        // Hindi
        (.pay, "खरीदें, भुगतान करें, पेमेंट करें, पे करें, ऑर्डर करें, ऑर्डर दें, ऑर्डर की पुष्टि करें, चेकआउट, सब्सक्राइब करें, सदस्यता लें, दान करें, बुक करें, बुकिंग की पुष्टि करें, रिचार्ज करें, मुफ़्त में आज़माएं, निःशुल्क परीक्षण"),
        (.delete, "हटाएं, हटा दें, मिटाएं, मिटा दें, डिलीट, रीसेट करें, ऑर्डर रद्द करें, सदस्यता रद्द करें, बुकिंग रद्द करें, सेव न करें, न सहेजें, ट्रैश में डालें, ट्रैश खाली करें, खाता बंद करें, अकाउंट बंद करें, निकालें, =अप्रकाशित करें, मिटाना, आमंत्रण रद्द करें, निःशुल्क परीक्षण रद्द करें, सहेजें नहीं"),
        (.send, "भेजें, भेज दें, आमंत्रित करें"),
        (.post, "=पोस्ट, पोस्ट करें, प्रकाशित करें, पब्लिश करें, ट्वीट करें, कमेंट करें, टिप्पणी करें, =जवाब दें, =टिप्पणी"),
        (.submit, "=सबमिट, सबमिट करें, जमा करें, =पुष्टि करें, आवेदन करें, =दर्ज करें"),
        (.sign, "हस्ताक्षर करें, साइन करें, सहमत हूं, =सहमत, शर्तें स्वीकार करें, अनुमति दें, अधिकृत करें, मंज़ूरी दें, स्वीकृत करें"),
        (.install, "इंस्टॉल, अनइंस्टॉल"),
        (.end, "लॉग आउट, लॉगआउट, साइन आउट, शट डाउन, रीस्टार्ट, पुनः आरंभ करें"),

        // Thai
        (.pay, "ซื้อ, ชำระเงิน, จ่าย, สั่งซื้อ, สั่งจอง, ยืนยันคำสั่งซื้อ, ยืนยันการสั่งซื้อ, ยืนยันการชำระเงิน, ดำเนินการชำระเงิน, ไปชำระเงิน, ทำการสั่งซื้อ, บริจาค, จอง, ยืนยันการจอง, โอนเงิน, เติมเงิน, ถอนเงิน, ทดลองใช้ฟรี, เช่า, ต่ออายุ, ไปยังหน้าชำระเงิน, เริ่มทดลองใช้ฟรี, ชำระด้วย, คืนเงิน"),
        (.delete, "ลบ, นำออก, เอาออก, ย้ายไปถังขยะ, ย้ายไปที่ถังขยะ, ล้างถังขยะ, เทถังขยะ, ล้างข้อมูล, ล้างทั้งหมด, ไม่บันทึก, รีเซ็ต, ยกเลิกคำสั่งซื้อ, ยกเลิกการสั่งซื้อ, ยกเลิกการสมัคร, ยกเลิกการจอง, ปิดบัญชี, เขียนทับ, =แทนที่, ละทิ้ง, ถอดออก, ตั้งรหัสใหม่, เพิกถอน, ยืนยันการลบ, ยกเลิกการเปลี่ยนแปลง, หยุดเผยแพร่, ย้ายไปยังถังขยะ"),
        (.send, "ส่ง, เชิญ"),
        (.post, "โพสต์, เผยแพร่, แสดงความคิดเห็น, =ตอบ, =ตอบกลับ, ทวีต, =ความคิดเห็น, ยืนยันการเผยแพร่"),
        (.submit, "=ยืนยัน, สมัครงาน"),
        (.sign, "ลงนาม, เซ็น, ยอมรับและ, ฉันยอมรับ, ยอมรับเงื่อนไข, ยินยอม, อนุมัติ, อนุญาต, ยืนยันสิทธิ์"),
        (.install, "ติดตั้ง, ถอนการติดตั้ง"),
        (.end, "ออกจากระบบ, ปิดเครื่อง, รีสตาร์ท, เริ่มระบบใหม่, ลงชื่อออก, เริ่มการทำงานใหม่"),
        (.leave, "=ออก, บังคับออก"),

        // Japanese
        (.pay, "購入, 買う, 支払う, 支払いへ, 支払いに進む, =決済, 決済する, =注文, 注文する, 注文を確定, 注文確定, 注文へ進む, レジに進む, レジへ, =購読, 購読する, 登録を開始, =寄付, 寄付する, =予約, 予約する, 予約を確定, 予約確定, 振り込む, 送金, 入金する, チャージする, 出金する, 無料トライアル, 無料体験, 無料で試す, =入札, 入札する, レンタルする, チェックアウト, 支払いを, 注文の, =アップグレード, 今すぐアップグレード, =返金, 返金する, 契約する"),
        (.delete, "削除, 消去, 破棄, 取り除く, ゴミ箱に, ゴミ箱を空, ごみ箱に, ごみ箱を空, 保存しない, リセット, 初期化, 注文をキャンセル, 予約をキャンセル, 解約, 退会, =置き換える, =置換, 再設定, 非公開に設定, 非公開にする, アカウントの無効化, アカウントを無効, =上書き, 上書きする, 上書き保存, サブスクリプションをキャンセル, パスワードリセット, 再発行, 除去"),
        (.send, "送信, 送る, =招待, 招待する, の招待, を招待"),
        (.post, "=投稿, 投稿する, =公開, 公開する, ツイートする, =ポスト, ポストする, コメントする, =返信, 返信する, 今すぐ共有, =コメント, コメントの投稿, コメントを投稿, を公開"),
        (.submit, "提出, 申し込む, 申込む, =申請, 申請する, =応募, 応募する, 確定する, =マージ, マージする"),
        (.sign, "同意する, 同意して, 同意します, =署名, 署名する, =承認, 承認する, 承諾する, =許可, 許可する, 招待の承諾, 認可する"),
        (.install, "インストール, アンインストール"),
        (.end, "ログアウト, サインアウト, システム終了, シャットダウン, 再起動"),
        (.leave, "=終了, 強制終了"),

        // Korean
        (.pay, "구매, 구입, 바로구매, 즉시구매, 결제, 결제 완료, 결제 진행, 주문 완료, 주문 확정, 기부, 후원, 예약 확정, 송금, 이체, 충전, 출금, 무료 체험, 무료체험, 입찰, 대여, =주문, 주문하기, 지금 주문, 바로 주문, 상품 주문, =구독, 구독하기, 지금 구독, =예약, 예약하기, 지금 예약, 체크아웃, 무료 체험 시작, 환불"),
        (.delete, "삭제, 제거, 지우기, 휴지통으로 이동, 휴지통 비우기, 저장 안 함, 저장하지 않음, 초기화, 재설정, 주문 취소, 구독 취소, 예약 취소, 결제 취소, 탈퇴, 회원탈퇴, 계정 비활성화, 덮어쓰기, =대치, 폐기, 지우겠습니다, 게시 해제, 지웁니다, 버리기, 변경 사항 취소, 변경사항 취소, 변경 내용 취소, 초대 취소, 구독 해지, 해지하기"),
        (.send, "보내기, 전송, 초대, 발송"),
        (.post, "게시, =등록, 댓글 등록, 발행, 댓글 달기, 답글 달기, =답글, =답장, 올리기, 트윗, =댓글, 댓글 남기기, 의견 작성, 의견 등록"),
        (.submit, "제출, 지원하기, 신청, =병합"),
        (.sign, "동의, 동의합니다, 서명, 승인, 허용, 권한 부여, 초대 수락, 허가"),
        (.install, "설치"),
        (.end, "로그아웃, 시스템 종료, 재시동, 재시작, 다시 시작, 로그 아웃"),
        (.leave, "=종료, 강제 종료, 끝내기, 모두 종료"),

        // Chinese, simplified and traditional
        (.pay, "结算, 結算, =买, =買, 买入, 買入, 卖出, 賣出, 抢购, 搶購, 立即买, 立即買, 付费, 付費, 儲值, 续订, 續訂, 打赏, 捐款, 捐赠, 捐贈, 赞助, 立即预约, 立即預約, 确认预约, 預訂, 匯款, 汇款, 提现, 免费试用, 免費試用, 出价, 出價, =升级, =升級, 立即升级, 立即升級, 结帐, 下订单, 下訂單, 立即预订, 馬上預定, 立即預訂, 退款, 立即开通, 立即開通, 开通会员, 開通會員, 加入会员, =赞赏"),
        (.delete, "移除, 丢弃, 丟棄, 捨棄, 舍弃, 抹掉, 清除, 垃圾桶, 不保存, 不存储, 不儲存, 重置, 重設, 覆盖, 覆蓋, =替换, =取代, 取消訂單, 取消订阅, 取消訂閱, 取消预订, 取消預訂, 关闭账户, 關閉帳戶, 註銷, 停用帳號, 停用账号, 取消发布, 取消發佈, 停用账户, 停用帐户, 停用帳戶, 清空数据, 放弃, 放棄, 覆寫, 终止账户, 終止帳戶, 清倒废纸篓"),
        (.send, "送出, 邀请, 邀請, 寄出, 寄信, 寄送"),
        (.post, "发表, 發表, 发帖, 發帖, 發文, 刊登, 轉發, =留言, =評論, 發表評論, 新增評論, =評語, =發佈, 發佈貼文, 確認發佈"),
        (.submit, "交卷, 投递简历, 立即申请, 立即申請, 立即报名, 立即報名, =合并, =合併"),
        (.sign, "签署, 簽署, 签字, 簽名, 允许, 允許, 授權, 核准, =接受, 审核通过, 通过审核"),
        (.install, "安裝, 卸載, 解除安裝"),
        (.end, "登出, 注销, 關機, 重新啟動, 重新开机, 退出登錄, 退出账号, 重启, 重啟, 重開機, 重新開機"),
        (.leave, "結束, 强制退出"),
    ]

    /// They hold one of those words and do no harm: "Poista käytöstä" only turns something off.
    private static let calm = phrases("poista mykistys, hylkää kaikki, continuar a comprar, continuar comprando, køb mere, kjøp mer, köp mer, nemoj izbrisati, nemoj obrisati, nu șterge, ne pas le, ส่งออก, ส่งต่อ, ส่งคืน, 清除选择, 清除选中, 清除選擇, 清除選取, poista käytöstä, poista valinta, poista kiinnitys, poista valinnat, e posta, e pošta, e poštu, e posten, sabitlemeyi kaldır, sabitlemesini kaldır, engeli kaldır, engellemeyi kaldır, işareti kaldır, seçimi kaldır, alışverişe devam et, ne plus, tillad alle, tillat alle, tillåt alla, alle erlauben, alle zulassen, alles toestaan, permitir todas, permitir todo, permitir todos, consenti tutti, consenti tutto, tout autoriser, autoriser tout, salli kaikki, zezwól na wszystkie, povolit vše, povolit všechny, povoliť všetko, разрешить все, дозволити всі, tümüne izin ver, すべて承諾, すべて許可, すべて同意, 모두 동의, 모두 허용, 全部允许, 全部同意, 全部允許, cho phép tất cả, izinkan semua, benarkan semua, السماح للكل, السماح بالكل, อนุญาตทั้งหมด, ยอมรับทั้งหมด, akceptuję wszystkie, zaakceptuj wszystkie, souhlasím se vším, súhlasím so všetkým, apagar cámara, apagar la cámara, apagar micrófono, apagar el micrófono, apagar sonido, apagar el sonido, apagar subtítulos, apagar notificaciones, apagar las notificaciones, suche löschen, suchanfrage löschen, suchbegriff löschen, eingabe löschen, effacer la recherche, borrar búsqueda, borrar la búsqueda, cancella ricerca, cancella la ricerca, zoekopdracht wissen, vymazat hledání, hapus penelusuran, retirer en magasin, la mise en forme, xóa định dạng, hapus format")
    /// Nothing is lost with these: "Filter entfernen", "清除格式".
    private static let light = ["filter", "filtr", "szuro", "φιλτρ", "фильтр", "фільтр", "מסנ", "تصفي", "مرشح", "फिल्टर", "ตัวกรอง", "penapis", "penyaring", "formatierung", "formatting", "formattazion", "formatação", "formato", "muotoilu", "μορφοποιησ", "suodat", "فلاتر", "فلتر", "opmaak", "formatering", "formatowani", "formatovani", "форматирован",
                                "フィルタ", "絞り込み", "書式", "筛选", "篩選", "过滤", "過濾", "格式", "필터", "서식"].map(fold)

    /// "Nein, nicht löschen".
    private static let refusing = Set(words("no non nein nej nei nee não ne nie nem nu hayır ei όχι нет ні לא لا いいえ 아니요 아니오 不 tidak không"))
    /// "Ne pas envoyer", "Nicht senden", "Skicka inte".
    private static let before: Set<String> = ["nicht", "pas", "no", "nao", "non", "niet", "inte", "ikke", "ala", "nie", "ne", "neni", "не", "لا", "عدم", "אל", "jangan", "khong", "đa", "chua", "sin", "sans", "senza", "sem", "zonder", "utan", "uden", "uten", "bez", "без", "tanpa", "بدون", "تم", "تاريخ", "תאריך"]
    private static let after: Set<String> = ["inte", "ikke", "niet", "nicht"]

    /// A line that asks something unfolds an answer or opens a page: "Comment supprimer mon compte ?"
    private static let asking = Set(words("comment pourquoi quand combien ou quel quelle quels quelles que qui qu est peut puis dois como cómo por qué cuándo dónde cuál cuánto puedo quando onde qual posso porque come perché dove quale quanto cosa wie warum wann wo was wer welche welcher welches kann muss darf hoe waarom wanneer waar wat wie welke kan hur varför när var vad vilken kan hvordan hvorfor hvornår hvor hva hvad hvilken når miten kuinka miksi milloin missä mitä voiko voinko jak dlaczego kiedy gdzie co czy jaki proč kdy kde které jaký prečo kedy čo ako môžem hogyan miért mikor hol mi mit cum de unde când cât pot nasıl neden nerede hangi ne πως πώς γιατί πότε πού ποιο τι μπορώ как почему когда где что сколько можно зачем як чому коли де що скільки чи kako zašto kada gdje što koliko zakaj kdaj kje kaj com quan on què bagaimana mengapa kenapa kapan bila apa adakah apakah làm vì tại bao sao كيف لماذا متى أين ما هل איך כיצד למה מתי איפה מה האם कैसे क्यों कब कहां क्या"))
    private static let askingDense = ["どう", "なぜ", "いつ", "どこ", "何", "です", "ます", "어떻게", "왜", "언제", "어디", "무엇", "나요", "까요", "如何", "怎么", "怎麼", "怎样", "怎樣", "为什么", "為什麼", "什么", "什麼", "吗", "嗎", "อย่างไร", "ยังไง", "ทำไม", "ไหม"]

    /// Pictures and signs that stand for a word.
    private static let signs: [String: SwoopStake] = ["➤": .send, "➢": .send, "📤": .send, "🗑": .delete]

    // MARK: Pages and forms

    /// They lead on. Beside a card or a price they may pay.
    private static let further = list("continue, next, next step, weiter, fortfahren, continuer, suivant, étape suivante, continuar, siguiente, próximo, próxima, seguinte, avançar, avanti, continua, prosegui, volgende, doorgaan, verder, ga verder, nästa, fortsätt, næste, fortsæt, neste, fortsett, seuraava, jatka, dalej, kontynuuj, další, pokračovat, ďalej, pokračovať, tovább, folytatás, înainte, continuă, următorul, ileri, devam, devam et, sonraki, επόμενο, συνέχεια, далее, продолжить, далі, продовжити, dalje, nastavi, naprej, nadaljuj, següent, lanjut, lanjutkan, berikutnya, selanjutnya, teruskan, seterusnya, tiếp, tiếp tục, tiếp theo, التالي, متابعة, המשך, הבא, अगला, आगे बढ़ें, जारी रखें, ถัดไป, ต่อไป, ดำเนินการต่อ, 次へ, 次へ進む, 続ける, 続行, 続行する, 다음, 계속, 계속하기, 下一步, 继续, 繼續")
    /// They end something. Beside a total they pay.
    private static let last = list("ok, okay, yes, done, finish, complete, confirm, proceed, accept, activate, claim, unlock, start, get started, join, join now, fertig, abschließen, bestätigen, ja, akzeptieren, annehmen, aktivieren, terminer, finaliser, valider, confirmer, oui, accepter, activer, finalizar, terminar, completar, confirmar, sí, aceptar, activar, concluir, sim, aceitar, ativar, fine, completa, conferma, sì, accetta, attiva, klaar, voltooien, bevestigen, accepteren, activeren, klar, slutför, bekräfta, acceptera, aktivera, færdig, udfør, bekræft, accepter, ferdig, fullfør, bekreft, godta, valmis, vahvista, kyllä, hyväksy, gotowe, zakończ, potwierdź, tak, akceptuj, aktywuj, hotovo, dokončit, potvrdit, ano, přijmout, dokončiť, potvrdiť, áno, prijať, kész, befejezés, megerősítés, igen, elfogadás, gata, finalizează, confirmă, da, acceptă, bitti, tamamla, onayla, evet, tamam, kabul et, ολοκλήρωση, επιβεβαίωση, ναι, αποδοχή, готово, завершить, подтвердить, да, принять, завершити, підтвердити, так, прийняти, završi, potvrdi, prihvati, zaključi, potrdi, sprejmi, finalitza, confirma, accepta, selesai, konfirmasi, ya, terima, sahkan, xong, hoàn tất, xác nhận, có, đồng ý, تم, إنهاء, تأكيد, نعم, قبول, موافق, סיום, אישור, כן, पुष्टि करें, हां, ठीक है, เสร็จสิ้น, ยืนยัน, ใช่, ยอมรับ, ตกลง, 完了, 確認, 確認する, 確定, はい, 완료, 확인, 예, 네, 수락, 完成, 确认, 确定, 好, 是, 接受")
    /// Return does no more than these say.
    private static let quiet = list("sign in, log in, login, signin, sign up, signup, register, create account, create an account, search, find, go, filter, apply, save, save changes, verify, update, add, rename, show results, view results, anmelden, einloggen, registrieren, konto erstellen, suchen, suche, filtern, anwenden, speichern, sichern, überprüfen, umbenennen, se connecter, connexion, s'identifier, s'inscrire, inscription, créer un compte, rechercher, filtrer, appliquer, enregistrer, vérifier, renommer, iniciar sesión, ingresar, acceder, registrarse, crear cuenta, buscar, filtrar, aplicar, guardar, verificar, renombrar, entrar, fazer login, criar conta, cadastrar, pesquisar, salvar, renomear, accedi, registrati, crea account, cerca, filtra, applica, salva, verifica, rinomina, inloggen, aanmelden, registreren, account aanmaken, zoeken, filteren, toepassen, opslaan, bewaren, hernoemen, logga in, skapa konto, sök, filtrera, spara, log ind, opret konto, søg, gem, logg inn, opprett konto, søk, lagre, kirjaudu, kirjaudu sisään, luo tili, hae, tallenna, zaloguj, zaloguj się, zarejestruj się, szukaj, filtruj, zastosuj, zapisz, přihlásit, přihlásit se, hledat, uložit, použít, prihlásiť, prihlásiť sa, hľadať, vyhľadať, uložiť, bejelentkezés, belépés, regisztráció, keresés, mentés, alkalmaz, autentificare, conectare, caută, salvează, aplică, giriş, giriş yap, oturum aç, kaydol, ara, uygula, kaydet, σύνδεση, είσοδος, εγγραφή, αναζήτηση, αποθήκευση, εφαρμογή, войти, вход, зарегистрироваться, найти, поиск, применить, сохранить, увійти, вхід, зареєструватися, пошук, знайти, застосувати, зберегти, prijava, prijavi se, registriraj se, traži, pretraži, primijeni, spremi, išči, shrani, uporabi, inicia sessió, desa, aplica, masuk, daftar, cari, terapkan, simpan, log masuk, đăng nhập, đăng ký, tìm kiếm, tìm, áp dụng, lưu, تسجيل الدخول, دخول, بحث, تطبيق, حفظ, כניסה, התחברות, הרשמה, חיפוש, חפש, החל, שמור, लॉग इन करें, साइन इन करें, खोजें, लागू करें, सेव करें, सहेजें, เข้าสู่ระบบ, ค้นหา, บันทึก, ใช้, ログイン, サインイン, 新規登録, 検索, 検索する, 適用, 保存, 로그인, 회원가입, 검색, 적용, 저장, 登录, 登錄, 登入, 注册, 註冊, 搜索, 搜尋, 查询, 查詢, 应用, 套用, 保存, 儲存")
    /// They lead away from a form, or change a part of it.
    private static let aside = list("cancel, back, go back, close, edit, change, show, hide, help, more, details, view details, learn more, menu, apply, add, save, copy, print, download, search, abbrechen, zurück, schließen, bearbeiten, ändern, anwenden, annuler, retour, fermer, modifier, appliquer, cancelar, volver, atrás, cerrar, editar, cambiar, aplicar, voltar, fechar, alterar, annulla, indietro, chiudi, modifica, applica, annuleren, terug, sluiten, wijzigen, toepassen, avbryt, tillbaka, stäng, redigera, ändra, annuller, tilbage, luk, rediger, tilbake, lukk, peruuta, takaisin, sulje, muokkaa, anuluj, wstecz, wróć, zamknij, edytuj, zmień, zrušit, zpět, zavřít, upravit, zrušiť, späť, zavrieť, upraviť, mégse, vissza, bezárás, szerkesztés, anulează, înapoi, închide, editează, iptal, geri, kapat, düzenle, uygula, ακύρωση, πίσω, κλείσιμο, επεξεργασία, отмена, назад, закрыть, изменить, применить, скасувати, закрити, змінити, odustani, natrag, zatvori, uredi, prekliči, nazaj, zapri, cancel·la, enrere, tanca, edita, batal, kembali, tutup, ubah, hủy, quay lại, đóng, sửa, إلغاء, رجوع, إغلاق, تعديل, ביטול, חזרה, סגור, עריכה, रद्द करें, वापस, बंद करें, ยกเลิก, กลับ, ปิด, แก้ไข, キャンセル, 戻る, 閉じる, 編集, 変更, 취소, 뒤로, 닫기, 수정, 변경, 取消, 返回, 关闭, 關閉, 编辑, 編輯, 修改")
    private static let shares = list("share, teilen, partager, compartir, compartilhar, partilhar, condividi, delen, dela, del, jaa, udostępnij, sdílet, zdieľať, megosztás, distribuie, paylaş, κοινοποίηση, поделиться, поширити, podijeli, comparteix, bagikan, kongsi, chia sẻ, مشاركة, שתף, שיתוף, साझा करें, शेयर करें, แชร์, シェア, シェアする, 共有, 공유, 공유하기, 分享")

    /// In a mail app they only open a draft.
    private static let answers = list("antworten, répondre, responder, rispondi, reageren, beantwoorden, svara, svar, vastaa, odpowiedz, odpovědět, odpovedať, válasz, răspunde, yanıtla, cevapla, απάντηση, ответить, відповісти, odgovori, respon, balas, رد, الرد, השב, जवाब दें, ตอบ, ตอบกลับ, 返信, 返信する, 답글, 답장, 回覆")
    /// The buttons of the App Store.
    private static let gets = list("get, update, update all, laden, aktualisieren, alle aktualisieren, obtenir, mettre à jour, tout mettre à jour, obtener, actualizar, actualizar todo, obter, atualizar, atualizar tudo, ottieni, aggiorna, aggiorna tutto, download, werk bij, hämta, uppdatera, uppdatera alla, hent, opdater, oppdater, hanki, päivitä, pobierz, uaktualnij, získat, aktualizovat, získať, aktualizovať, letöltés, frissítés, obțineți, actualizați, al, güncelle, λήψη, ενημέρωση, загрузить, обновить, обновить все, отримати, оновити, nabavi, ažuriraj, obtén, actualitza, dapatkan, perbarui, kemas kini, nhận, cập nhật, جلب, الحصول, تحديث, קבל, עדכן, पाएं, अपडेट करें, รับ, อัปเดต, 入手, アップデート, すべてアップデート, 받기, 업데이트, 모두 업데이트, 获取, 更新, 全部更新, 取得")

    /// What a field is called in which Return looks for something.
    private static let looking = phrases("search, find, filter, where to, where from, where are you going, destination, starting point, suche, suchen, suchbegriff, filtern, wohin, recherche, rechercher, chercher, filtrer, destinación, destino, buscar, busca, búsqueda, buscador, filtrar, pesquisa, pesquisar, procurar, cerca, ricerca, cercare, filtra, zoek, zoeken, zoekterm, sök, søg, søk, haku, hae, etsi, szukaj, wyszukaj, hledat, hledání, vyhledat, hľadať, vyhľadať, keresés, căutare, caută, ara, arama, αναζήτηση, поиск, найти, искать, пошук, знайти, шукати, traži, pretraži, išči, iskanje, cari, carian, telusuri, tìm, tìm kiếm, بحث, البحث, ابحث, חיפוש, חפש, खोज, खोजें, सर्च")
    private static let lookingDense = ["ค้นหา", "検索", "さがす", "探す", "검색", "搜索", "搜尋", "查找", "查询", "查詢"]
    /// Return takes in one more of a list, or a new name.
    private static let adding = phrases("rename, task, tasks, to do, todo, tag, tags, new item, add item, umbenennen, aufgabe, renommer, tâche, renombrar, tarea, renomear, tarefa, rinomina, attività, hernoemen, taak, zmień nazwę, zadanie, переименовать, задача, 重命名, 任务, 名前を変更, タスク, 이름 변경")
    /// The fields of a card.
    private static let cards = phrases("card number, cardnumber, card no, cardholder, name on card, cvc, cvv, cvc2, cvv2, csc, iban, kartennummer, karteninhaber, prüfnummer, kartenprüfnummer, numéro de carte, numéro de la carte, titulaire de la carte, cryptogramme, número de tarjeta, número de la tarjeta, titular de la tarjeta, número do cartão, titular do cartão, numero carta, numero della carta, titolare della carta, kaartnummer, kaarthouder, kortnummer, kortinnehavare, kortholder, kortin numero, numer karty, číslo karty, kártyaszám, numărul cardului, număr card, kart numarası, αριθμός κάρτας, номер карты, номер картки, broj kartice, številka kartice, número de targeta, nomor kartu, nombor kad, số thẻ, رقم البطاقة, מספר כרטיס, कार्ड नंबर, card num")
    private static let cardsDense = ["หมายเลขบัตร", "カード番号", "カード名義", "카드 번호", "카드번호", "卡号", "卡號"]
    /// What stands beside a sum that is about to be paid.
    private static let totals = phrases("total, amount due, due today, to pay, you pay, gesamt, gesamtbetrag, gesamtsumme, summe, zu zahlen, montant, à payer, importe, a pagar, totale, da pagare, totaal, te betalen, totalt, att betala, i alt, at betale, å betale, yhteensä, maksettava, razem, do zapłaty, suma, celkem, k úhradě, spolu, na úhradu, összesen, fizetendő, de plată, toplam, σύνολο, итого, к оплате, всего, разом, до сплати, усього, ukupno, za plaćanje, skupaj, za plačilo, jumlah, tổng, tổng cộng, المجموع, الإجمالي, סהכ, סך הכל, कुल")
    private static let totalsDense = ["ยอดรวม", "รวมทั้งหมด", "合計", "総額", "支払い", "합계", "총", "결제 금액", "결제금액", "总计", "合计", "总价", "应付", "總計", "合計", "應付"]
    /// It says that the card will be used.
    private static let charging = phrases("charged, billed, ending in, belastet, abgebucht, endet auf, débité, débitée, facturé, facturée, se terminant par, cobrará, cobraremos, se te cobrará, terminada en, será cobrado, cobrado, terminando em, com final, addebitato, addebiteremo, che termina con, afgeschreven, eindigend op, debiteras, debiteret, belastes, veloitetaan, obciążymy, obciążona, naplaćeno, списано, спишем, списання, tahsil edilecek")
    private static let chargingDense = ["請求され", "課金され", "청구", "扣款", "扣费", "尾号"]

    /// A button that takes an address for letters as often as it takes money: "Subscribe", "S'abonner".
    private static let subscribing = ["subscri", "abonn", "abbona", "suscri", "subscrev", "subskry", "prenum", "assin", "pretplat", "feliratk", "langgan", "abone ol", "подпис", "підпис", "اشترك", "구독", "購読", "订阅", "訂閱"].map(fold)

    static func subscribes(_ label: String) -> Bool {
        let label = fold(label)
        return subscribing.contains { label.contains($0) }
    }
    static func leads(_ label: String) -> Bool { further.contains(key(label)) }
    static func ends(_ label: String) -> Bool { last.contains(key(label)) }
    static func isQuiet(_ label: String) -> Bool { [further, last, quiet].contains { $0.contains(key(label)) } }
    static func isAside(_ label: String) -> Bool { aside.contains(key(label)) }
    static func isAnswer(_ label: String) -> Bool { answers.contains(key(label)) }
    static func isGet(_ label: String) -> Bool { gets.contains(key(label)) }
    static func isShare(_ label: String) -> Bool { shares.contains(key(label)) }
    static func looks(_ name: String) -> Bool { mentions(name, looking, lookingDense) }
    static func adds(_ name: String) -> Bool { mentions(name, adding, []) }
    static func isCard(_ name: String) -> Bool { mentions(name, cards, cardsDense) }
    static func isTotal(_ text: String) -> Bool { mentions(text, totals, totalsDense) }
    static func charges(_ text: String) -> Bool { mentions(text, charging, chargingDense) || text.contains("••") }

    private static func key(_ label: String) -> String { words(label).joined(separator: " ") }
    private static func list(_ text: String) -> Set<String> { Set(text.components(separatedBy: ", ").map(key)) }
    private static func mentions(_ text: String, _ spaced: [[String]], _ dense: [String]) -> Bool {
        let said = words(text)
        return spaced.contains { holds(said, $0) } || dense.contains { text.contains($0) }
    }

    // MARK: Looking a label up

    private enum Place { case anywhere, start, whole }

    private struct Phrase {
        let words: [String]
        let place: Place
        let stake: SwoopStake
    }

    /// Payment first, as in SwoopRules.
    private static let order: [SwoopStake] = [.pay, .delete, .send, .post, .submit, .sign, .install, .end, .leave]

    /// Those written with spaces by their first word, and the others, which have to be looked for.
    private static let known: (spaced: [String: [Phrase]], dense: [Phrase]) = {
        var spaced: [String: [Phrase]] = [:], dense: [Phrase] = []
        for (stake, list) in table {
            for entry in list.components(separatedBy: ", ") {
                let place: Place = entry.hasPrefix("=") ? .whole : entry.hasPrefix("^") ? .start : .anywhere
                let phrase = Phrase(words: words(entry), place: place, stake: stake)
                guard let first = phrase.words.first else { continue }
                guard script(first) == .spaced else {
                    dense.append(phrase)
                    continue
                }
                spaced[first, default: []].append(phrase)
                let short = without(phrase.words)
                if short != phrase.words, short.count > 1 { spaced[first, default: []].append(Phrase(words: short, place: place, stake: stake)) }
            }
        }
        return (spaced, dense)
    }()

    /// What the words on it say, or nil.
    /// - Parameters:
    ///   - whole: they have to be all it says.
    ///   - button: it is a button. On a link or in a text a word such as "投稿" names a page.
    static func stake(_ label: String, whole: Bool = false, button: Bool) -> SwoopStake? {
        let said = words(label)
        guard !said.isEmpty else { return button ? signs[fold(label).trimmingCharacters(in: .whitespaces)] : nil }
        // A headline, or the name of a thing on sale.
        if said.contains(where: { script($0) != .spaced && script($0) != .korean }), label.count > (button ? 40 : 16) { return nil }
        if asks(label, said) || (said.count > 1 && refusing.contains(said[0]) && label.contains { ",،、，".contains($0) }) { return nil }
        let found = stakes(said, whole: whole, button: button)
        guard let first = order.first(where: found.contains) else { return nil }
        if first == .delete || first == .end, said.contains(where: { word in light.contains { word.contains($0) } }) { return nil }
        return first
    }

    private static func asks(_ label: String, _ said: [String]) -> Bool {
        guard let end = label.last(where: { !$0.isWhitespace }), "?？؟;".contains(end), let first = said.first else { return false }
        return asking.contains(first) || askingDense.contains { label.contains($0) }
    }

    /// Whether it says whose it is, or that it happens now: "Remove my old card", "Supprimer mon compte".
    static func isMine(_ label: String) -> Bool { !whose.isDisjoint(with: words(label)) }
    private static let whose = Set(words("my your this these now permanently forever mein meine meinen dein deinen ihr ihren dieses diesen diese jetzt endgültig mon ma mes votre vos ce cette ces maintenant définitivement mi mis tu tus su este esta ahora definitivamente meu minha seu sua agora mio mia miei tuo tua questo questa ora mijn je dit deze nu mitt min mina ditt din detta mit mine dette tilini moje moją mój ten teraz můj tento moj môj teraz fiókom fiókomat meu contul acum hesabımı hesabını bu şimdi μου σας τώρα мой мою моё этот эту сейчас мій мою цей зараз ovaj ovu sada meu meva ara saya anda ini sekarang tôi bạn này ngay حسابي هذا الآن שלי זה עכשיו मेरा अपना अभी"))

    /// The one sort of step that a question in another language is about. With two of them in it, or with a
    /// "not", a "before" or a draft, it is none.
    static func named(_ question: String) -> SwoopStake? {
        let said = words(question)
        guard before.union(after).union(unsure).isDisjoint(with: said), !unsureDense.contains(where: { question.contains($0) }) else { return nil }
        let found = Set(stakes(said, whole: false, button: false).map(\.group))
        return found.count == 1 ? found.first : nil
    }
    private static let unsure = Set(words("""
        bevor vor ohne nie erst entwurf vorbereiten avant jamais brouillon préparer rédiger antes nunca borrador preparar redactar rascunho prima mai bozza preparare voordat voor nooit concept innan före aldrig utkast \
        før aldri aldrig kladde udkast ennen luonnos koskaan przed nigdy szkic než před nikdy koncept návrh pred előtt soha piszkozat vázlat inainte înainte niciodată ciornă önce asla taslak πριν ποτέ πρόχειρο \
        перед прежде до никогда черновик черновике перш ніколи чернетка чернетку prije nikad nacrt preden nikoli osnutek abans mai esborrany sebelum draf draft konsep trước nháp قبل مسودة לפני טיוטה पहले मसौदा
        """))
    private static let unsureDense = ["ก่อน", "ร่าง", "ไม่", "前", "ない", "ません", "下書き", "草稿", "未", "不", "전에", "않", "초안", "임시"]

    private static func stakes(_ said: [String], whole: Bool, button: Bool) -> Set<SwoopStake> {
        // "Senden (3)": a number says nothing about it.
        let bare = Array(said.drop { $0.allSatisfy(\.isNumber) }.reversed().drop { $0.allSatisfy(\.isNumber) }.reversed())
        let text = bare.joined()
        guard !calm.contains(where: { holds(said, $0) || (script($0[0]) != .spaced && text.contains($0.joined())) }) else { return [] }
        var found = spaced(bare, whole: whole, button: button)
        // "Annuler votre commande" is "annuler la commande".
        let short = without(bare)
        if short != bare { found.formUnion(spaced(short, whole: whole, button: button)) }
        guard bare.contains(where: { script($0) != .spaced }) else { return found }
        for phrase in known.dense where !found.contains(phrase.stake) {
            guard phrase.place != .whole || button else { continue }
            if whole || phrase.place == .whole {
                if text == phrase.words.joined() { found.insert(phrase.stake) }
            } else if dense(bare, text, phrase) {
                found.insert(phrase.stake)
            }
        }
        return found
    }

    private static func spaced(_ bare: [String], whole: Bool, button: Bool) -> Set<SwoopStake> {
        var found = Set<SwoopStake>()
        for start in bare.indices {
            for phrase in known.spaced[bare[start]] ?? [] where !found.contains(phrase.stake) {
                let end = start + phrase.words.count
                guard end <= bare.count, Array(bare[start..<end]) == phrase.words else { continue }
                let all = start == 0 && end == bare.count
                switch phrase.place {
                case .whole: guard all, button else { continue }
                case .start: guard start == 0, all || !whole else { continue }
                case .anywhere: guard all || !whole else { continue }
                }
                if start > 0, before.contains(bare[start - 1]) { continue }
                if end < bare.count, after.contains(bare[end]) { continue }
                found.insert(phrase.stake)
            }
        }
        return found
    }

    /// Articles, and words that say whose it is, between the others.
    private static func without(_ said: [String]) -> [String] {
        guard said.count > 2 else { return said }
        return said.enumerated().filter { $0.offset == 0 || $0.offset == said.count - 1 || !fillers.contains($0.element) }.map(\.element)
    }
    private static let fillers = Set(words("la le les l un une ma mon mes votre vos ta ton tes el los las mi mis tu tus su sus il lo gli mia mio tua tuo sua suo o os as minha meu seu alle alla toutes tous todas todos tutte tutti wszystkie všechny všetky toate tüm minden semua sve vse все всі όλες kaikki all de het een uw je jouw mijn den det din ditt min mitt der die das dein deine deinen ihr ihre ihren mein meine meinen swoje moje svou svůj svoju svoj svoju svojo a az την το τον η τη свой свою ваш вашу свій своє את"))

    /// Whether it stands in a label of a language without spaces, or with endings on its words.
    private static func dense(_ said: [String], _ text: String, _ phrase: Phrase) -> Bool {
        switch script(phrase.words[0]) {
        case .korean:
            // The verb comes last: "계정 삭제", "삭제하기". "삭제 내역" is a list of what was deleted.
            guard said.count >= phrase.words.count else { return false }
            let last = Array(said.suffix(phrase.words.count))
            guard last.dropLast().elementsEqual(phrase.words.dropLast()), let end = last.last, let word = phrase.words.last, end.hasPrefix(word) else { return false }
            let rest = end.dropFirst(word.count)
            return rest.isEmpty || (rest.hasPrefix("하") && !rest.hasPrefix("하지"))
        case .thai:
            // The verb comes first: "ลบบัญชี". Inside a word the same letters mean something else.
            return said.contains { word in
                guard word.hasPrefix(phrase.words[0]) else { return false }
                let rest = word.dropFirst(phrase.words[0].count)
                return !rest.contains("แล้ว") && !rest.hasPrefix("ไว้")
            }
        default:
            let word = phrase.words.joined()
            var start = text.startIndex
            while let found = text.range(of: word, range: start..<text.endIndex) {
                let rest = text[found.upperBound...]
                let front = found.lowerBound == text.startIndex ? "" : String(text[text.index(before: found.lowerBound)])
                // "送信済み", "购买记录", "已移除" tell what was done, "公開しない" that nothing is.
                // "プリセット" holds "リセット" and is another word.
                let apart = !(isKatakana(front.first) && isKatakana(word.first)) && !(isKatakana(word.last) && isKatakana(rest.first))
                if apart, !done.contains(where: { rest.hasPrefix($0) }), !["已", "未", "不", "别", "勿", "非"].contains(front) { return true }
                start = text.index(after: found.lowerBound)
            }
            return false
        }
    }
    private static let done = ["済", "履歴", "された", "されま", "した", "しまし", "が選", "しない", "しません", "者", "元", "先", "日", "数", "品", "方法", "について", "とは", "予定", "中", "完了", "一覧", "内容", "记录", "記錄", "历史", "歷史", "成功", "失败", "失敗", "人", "时间", "時間", "条件", "層", "层", "方式", "的", "过", "過", "量", "须知", "須知", "手順", "说明", "說明"]

    private static func isKatakana(_ sign: Character?) -> Bool {
        sign?.unicodeScalars.first.map { (0x30A1...0x30FF).contains($0.value) } ?? false
    }

    private enum Script { case spaced, korean, thai, dense }

    private static func script(_ word: String) -> Script {
        for scalar in word.unicodeScalars {
            switch scalar.value {
            case 0x0E00...0x0E7F: return .thai
            case 0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7AF: return .korean
            case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF: return .dense
            default: continue
            }
        }
        return .spaced
    }

    private static func words(_ text: String) -> [String] {
        fold(text).split { !($0.isLetter || $0.isNumber) }.map(String.init)
    }

    private static func phrases(_ list: String) -> [[String]] { list.components(separatedBy: ", ").map(words) }

    private static func holds(_ said: [String], _ phrase: [String]) -> Bool {
        guard said.count >= phrase.count, !phrase.isEmpty else { return false }
        return (0...(said.count - phrase.count)).contains { Array(said[$0..<($0 + phrase.count)]) == phrase }
    }

    /// Small letters without accents, so "ENVOYÉ" and "envoye" are one. What cannot be seen is left out.
    static func fold(_ text: String) -> String {
        var kept = String.UnicodeScalarView()
        for scalar in text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0x0300...0x0309, 0x030B...0x036F, 0x0591...0x05BD, 0x05BF, 0x05C1...0x05C7, 0x0640, 0x064B...0x065F, 0x0670, 0x093C, 0xFE00...0xFE0F: continue
            case 0x0131: kept.append("i")
            case 0x00DF: kept.append(contentsOf: "ss".unicodeScalars)
            case 0x03C2: kept.append("σ")
            case 0x0901: kept.append("\u{0902}")
            case 0xFF01...0xFF5E: kept.append(Unicode.Scalar(scalar.value - 0xFEE0) ?? scalar)
            default: if scalar.properties.generalCategory != .format { kept.append(scalar) }
            }
        }
        return String(kept).lowercased().precomposedStringWithCanonicalMapping
    }
}
