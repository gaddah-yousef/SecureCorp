from pathlib import Path
import imaplib, ssl, smtplib, time
from email.message import EmailMessage
ctx=ssl.create_default_context(cafile="/etc/ssl/certs/securecorp-services.crt")
password=Path("/root/securecorp/analyst.pass").read_text().strip()
host="mail.securecorp.test"
msg=EmailMessage()
msg['From']=msg['To']='socops@securecorp.test'
msg['Subject']='SecureCorp test '+str(int(time.time()))
msg.set_content('Test interne SMTP et IMAP')
with smtplib.SMTP(host,587,timeout=10) as s:
    s.starttls(context=ctx)
    s.login('socops',password)
    s.send_message(msg)
time.sleep(4)
with imaplib.IMAP4_SSL(host,993,ssl_context=ctx,timeout=10) as i:
    i.login('socops',password)
    print('IMAP', i.select('INBOX',readonly=True))
    for subject in (msg['Subject'],'Refus WAF'):
        print(subject,i.search(None,'SUBJECT','"'+subject+'"'))
