#!/usr/bin/env python3
"""
Knowledge Base Setup Script per Amazon Bedrock

Questo script:
1. Clona il repository GitLab della Landing Zone (richiede VPN aziendale)
2. Si disconnette dalla VPN
3. Crea una Knowledge Base su Amazon Bedrock
4. Carica i documenti nella Knowledge Base
5. Restituisce l'ID della Knowledge Base per configurazione .env

Autore: System
Data: 2025-10-29
"""

import os
import sys
import time
import boto3
from botocore.exceptions import ClientError
import subprocess
import shutil
import json
from pathlib import Path
from typing import Optional, Dict, List
from dotenv import load_dotenv
import logging
import io

# Force UTF-8 output su Windows PRIMA di configurare logging
if sys.platform == 'win32':
    # Configura stdout e stderr per usare UTF-8
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
        sys.stderr.reconfigure(encoding='utf-8')
    else:
        # Fallback per versioni Python pi vecchie
        import codecs
        sys.stdout = codecs.getwriter('utf-8')(sys.stdout.detach())
        sys.stderr = codecs.getwriter('utf-8')(sys.stderr.detach())

# Setup logging con encoding UTF-8 per supportare emoji su Windows
# Usa uno stream wrapper UTF-8 per il console handler
console_stream = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', line_buffering=True)

logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler('kb_setup.log', encoding='utf-8'),
        logging.StreamHandler(console_stream)
    ]
)
logger = logging.getLogger(__name__)


class KnowledgeBaseSetup:
    """Gestisce il setup della Knowledge Base per Amazon Bedrock"""
    
    def __init__(self):
        """Inizializza il setup caricando le variabili d'ambiente"""
        # Carica .env dalla root del progetto
        env_path = Path(__file__).parent.parent / '.env'
        load_dotenv(env_path)
        
        self.gitlab_repo_url = os.getenv('GITLAB_REPO_URL', 'https://gitlab.alm.poste.it/hybridcloud/hybrid-core-technology/aws/landingzone')
        self.aws_region = os.getenv('AWS_REGION', 'eu-west-1')
        self.kb_name = os.getenv('KB_NAME', 'LandingZone-Documentation-KB')
        self.clone_dir = Path(__file__).parent / 'landingzone-clone'
        self.max_retries = 3
        self.retry_delay = 5  # secondi
        
        # Boto3 clients (verranno inizializzati dopo)
        self.bedrock_agent = None
        self.s3_client = None
        self.iam_client = None
        self.aoss_client = None  # OpenSearch Serverless
        
    def clone_gitlab_repo(self) -> bool:
        """
        Clona il repository GitLab della Landing Zone
        Returns:
            True se successo, False altrimenti
        """
        logger.info(" Inizio clone del repository GitLab...")
        logger.info("  Assicurati di essere connesso alla VPN aziendale prima di procedere")
        
        # Rimuovi directory esistente se presente
        if self.clone_dir.exists():
            logger.info(f"  Rimuovo clone esistente: {self.clone_dir}")
            shutil.rmtree(self.clone_dir)
        
        # Clone con retry
        for attempt in range(1, self.max_retries + 1):
            try:
                logger.info(f" Tentativo {attempt}/{self.max_retries}...")
                
                result = subprocess.run(
                    ['git', 'clone', self.gitlab_repo_url, str(self.clone_dir)],
                    capture_output=True,
                    text=True,
                    timeout=120
                )
                
                if result.returncode == 0:
                    logger.info(f" Clone completato con successo!")
                    return True
                else:
                    logger.error(f" Errore clone: {result.stderr}")
                    
            except subprocess.TimeoutExpired:
                logger.warning(f"  Timeout al tentativo {attempt}")
            except Exception as e:
                logger.error(f" Errore: {e}")
            
            if attempt < self.max_retries:
                logger.info(f" Attendo {self.retry_delay} secondi prima del prossimo tentativo...")
                time.sleep(self.retry_delay)
        
        logger.error(" Impossibile clonare il repository dopo tutti i tentativi")
        logger.error("   Verifica:")
        logger.error("   1. VPN aziendale connessa")
        logger.error("   2. Git installato e configurato")
        logger.error("   3. Credenziali GitLab corrette")
        return False
    
    def disconnect_vpn(self):
        """
        Suggerisce all'utente di disconnettersi dalla VPN
        """
        logger.warning("  AZIONE RICHIESTA:")
        logger.warning("   Per connetterti ad AWS Bedrock, devi DISCONNETTERTI dalla VPN aziendale")
        logger.warning("   Disconnetti manualmente la VPN e premi INVIO per continuare...")
        input()
        
        logger.info(" Continuazione con setup AWS...")
        return True
    
    def init_aws_clients(self):
        """Inizializza i client AWS dopo la disconnessione VPN"""
        logger.info(" Inizializzazione client AWS...")
        
        try:
            self.bedrock_agent = boto3.client('bedrock-agent', region_name=self.aws_region)
            self.s3_client = boto3.client('s3', region_name=self.aws_region)
            self.iam_client = boto3.client('iam', region_name=self.aws_region)
            self.aoss_client = boto3.client('opensearchserverless', region_name=self.aws_region)
            
            logger.info(" Client AWS inizializzati")
            return True
        except Exception as e:
            logger.error(f" Errore inizializzazione AWS: {e}")
            return False
    
    def verify_kb_exists(self, kb_id: str) -> bool:
        """
        Verifica se una Knowledge Base esiste su AWS
        Args:
            kb_id: ID della Knowledge Base da verificare
        Returns:
            True se esiste, False altrimenti
        """
        if not kb_id or kb_id.strip() == "":
            return False
            
        try:
            logger.info(f"[VERIFY] Verifico esistenza Knowledge Base: {kb_id}")
            response = self.bedrock_agent.get_knowledge_base(knowledgeBaseId=kb_id)
            
            kb_status = response['knowledgeBase']['status']
            kb_name = response['knowledgeBase']['name']
            
            logger.info(f"[OK] Knowledge Base trovata!")
            logger.info(f"  Nome: {kb_name}")
            logger.info(f"  Status: {kb_status}")
            logger.info(f"  Region: {self.aws_region}")
            
            return True
            
        except ClientError as e:
            error_code = e.response['Error']['Code']
            if error_code == 'ResourceNotFoundException':
                logger.warning(f"[WARN] Knowledge Base {kb_id} NON trovata su AWS")
                logger.warning(f"  Probabile causa: KB cancellata o ID errato")
                return False
            else:
                logger.error(f"[ERROR] Errore verifica KB: {error_code} - {e}")
                return False
        except Exception as e:
            logger.error(f"[ERROR] Errore imprevisto verifica KB: {e}")
            return False
    
    def find_existing_kb_bucket(self) -> Optional[str]:
        """
        Cerca un bucket S3 esistente per la Knowledge Base
        Returns:
            Nome del bucket se trovato, None altrimenti
        """
        try:
            response = self.s3_client.list_buckets()
            for bucket in response['Buckets']:
                bucket_name = bucket['Name']
                if bucket_name.startswith('bedrock-kb-landingzone-'):
                    logger.info(f" Bucket esistente trovato: {bucket_name}")
                    return bucket_name
            return None
        except Exception as e:
            logger.warning(f"  Errore ricerca bucket: {e}")
            return None
    
    def create_s3_bucket(self) -> Optional[str]:
        """
        Crea un bucket S3 per i documenti della Knowledge Base
        Returns:
            Nome del bucket se successo, None altrimenti
        """
        # Controlla se esiste gi un bucket
        existing_bucket = self.find_existing_kb_bucket()
        if existing_bucket:
            logger.info(f"  Riuso bucket esistente: {existing_bucket}")
            return existing_bucket
        
        bucket_name = f"bedrock-kb-landingzone-{int(time.time())}"
        
        logger.info(f" Creazione bucket S3: {bucket_name}...")
        
        try:
            if self.aws_region == 'us-east-1':
                self.s3_client.create_bucket(Bucket=bucket_name)
            else:
                self.s3_client.create_bucket(
                    Bucket=bucket_name,
                    CreateBucketConfiguration={'LocationConstraint': self.aws_region}
                )
            
            # Abilita versioning
            self.s3_client.put_bucket_versioning(
                Bucket=bucket_name,
                VersioningConfiguration={'Status': 'Enabled'}
            )
            
            logger.info(f" Bucket creato: {bucket_name}")
            return bucket_name
            
        except Exception as e:
            logger.error(f" Errore creazione bucket: {e}")
            return None
    
    def upload_documents_to_s3(self, bucket_name: str) -> bool:
        """
        Carica i documenti clonati su S3 (solo se non gi presenti)
        Args:
            bucket_name: Nome del bucket S3
        Returns:
            True se successo, False altrimenti
        """
        logger.info(f" Upload documenti su S3: {bucket_name}...")
        
        # Controlla se ci sono gi file nel bucket
        try:
            response = self.s3_client.list_objects_v2(Bucket=bucket_name, MaxKeys=1)
            if 'Contents' in response and len(response['Contents']) > 0:
                logger.info(f"  Bucket gi contiene documenti, salto upload")
                return True
        except Exception as e:
            logger.debug(f"   Bucket vuoto o errore lista: {e}")
        
        # Tipi di file da caricare (documentazione)
        valid_extensions = {'.md', '.txt', '.pdf', '.rst', '.adoc', '.html'}
        uploaded_count = 0
        
        try:
            for file_path in self.clone_dir.rglob('*'):
                if file_path.is_file() and file_path.suffix.lower() in valid_extensions:
                    # Key S3 relativo alla root del clone
                    s3_key = str(file_path.relative_to(self.clone_dir)).replace('\\', '/')
                    
                    logger.debug(f"    Upload: {s3_key}")
                    
                    self.s3_client.upload_file(
                        str(file_path),
                        bucket_name,
                        s3_key
                    )
                    uploaded_count += 1
            
            logger.info(f" Upload completato: {uploaded_count} file caricati")
            return uploaded_count > 0
            
        except Exception as e:
            logger.error(f" Errore upload documenti: {e}")
            return False
    
    def find_existing_kb_role(self) -> Optional[str]:
        """
        Cerca un ruolo IAM esistente per la Knowledge Base
        Returns:
            ARN del ruolo se trovato, None altrimenti
        """
        try:
            response = self.iam_client.list_roles()
            for role in response['Roles']:
                role_name = role['RoleName']
                if role_name.startswith('BedrockKBRole-'):
                    logger.info(f" Ruolo IAM esistente trovato: {role_name}")
                    return role['Arn']
            return None
        except Exception as e:
            logger.warning(f"  Errore ricerca ruolo IAM: {e}")
            return None
    
    def create_kb_iam_role(self) -> Optional[str]:
        """
        Crea il ruolo IAM per la Knowledge Base
        Returns:
            ARN del ruolo se successo, None altrimenti
        """
        # Controlla se esiste gi un ruolo
        existing_role = self.find_existing_kb_role()
        if existing_role:
            logger.info(f"  Riuso ruolo IAM esistente: {existing_role}")
            return existing_role
        
        role_name = f"BedrockKBRole-{int(time.time())}"
        
        logger.info(f" Creazione ruolo IAM: {role_name}...")
        
        # Trust policy per Bedrock
        trust_policy = {
            "Version": "2012-10-17",
            "Statement": [
                {
                    "Effect": "Allow",
                    "Principal": {
                        "Service": "bedrock.amazonaws.com"
                    },
                    "Action": "sts:AssumeRole"
                }
            ]
        }
        
        try:
            response = self.iam_client.create_role(
                RoleName=role_name,
                AssumeRolePolicyDocument=json.dumps(trust_policy),
                Description="Role for Bedrock Knowledge Base to access S3"
            )
            
            role_arn = response['Role']['Arn']
            
            # Attach policy per S3 e Bedrock
            self.iam_client.attach_role_policy(
                RoleName=role_name,
                PolicyArn='arn:aws:iam::aws:policy/AmazonBedrockFullAccess'
            )
            
            self.iam_client.attach_role_policy(
                RoleName=role_name,
                PolicyArn='arn:aws:iam::aws:policy/AmazonS3FullAccess'
            )
            
            # Crea inline policy per OpenSearch Serverless
            opensearch_policy = {
                "Version": "2012-10-17",
                "Statement": [
                    {
                        "Effect": "Allow",
                        "Action": [
                            "aoss:APIAccessAll"
                        ],
                        "Resource": "*"
                    }
                ]
            }
            
            self.iam_client.put_role_policy(
                RoleName=role_name,
                PolicyName='OpenSearchServerlessAccess',
                PolicyDocument=json.dumps(opensearch_policy)
            )
            
            logger.info(f" Ruolo IAM creato: {role_arn}")
            logger.info(f"    Policy OpenSearch Serverless aggiunta")
            
            # Attendi che il ruolo si propaghi
            logger.info(" Attendo propagazione ruolo IAM (10 secondi)...")
            time.sleep(10)
            
            return role_arn
            
        except Exception as e:
            logger.error(f" Errore creazione ruolo IAM: {e}")
            return None
    
    def get_policy_version(self, policy_name: str, policy_type: str) -> str:
        """
        Ottiene la versione corrente di una policy
        Args:
            policy_name: Nome della policy
            policy_type: Tipo (data, encryption, network)
        Returns:
            Version string della policy
        """
        try:
            if policy_type == 'data':
                response = self.aoss_client.get_access_policy(name=policy_name, type='data')
                return response['accessPolicyDetail']['policyVersion']
            elif policy_type == 'encryption':
                response = self.aoss_client.get_security_policy(name=policy_name, type='encryption')
                return response['securityPolicyDetail']['policyVersion']
            elif policy_type == 'network':
                response = self.aoss_client.get_security_policy(name=policy_name, type='network')
                return response['securityPolicyDetail']['policyVersion']
        except Exception as e:
            logger.debug(f"Errore recupero versione policy: {e}")
            return ""
    
    def create_aoss_security_policies(self, collection_name: str, kb_role_arn: Optional[str] = None) -> bool:
        """
        Crea le security policies necessarie per OpenSearch Serverless
        Args:
            collection_name: Nome della collection
            kb_role_arn: ARN del ruolo IAM della Knowledge Base (opzionale)
        Returns:
            True se successo, False altrimenti
        """
        logger.info(" Creazione security policies per OpenSearch Serverless...")
        
        try:
            # Estrai timestamp dal nome collection per creare nomi brevi
            # collection_name = "kb-collection-1761695573"
            # policy_name max 32 chars, usiamo "kb-pol-{timestamp}-{type}"
            timestamp = collection_name.split('-')[-1]  # Estrae il timestamp
            
            # 1. Encryption Policy (max 32 chars: "kb-enc-1761695573" = 18 chars)
            encryption_policy_name = f"kb-enc-{timestamp}"
            encryption_policy = {
                "Rules": [
                    {
                        "ResourceType": "collection",
                        "Resource": [f"collection/{collection_name}"]
                    }
                ],
                "AWSOwnedKey": True
            }
            
            try:
                self.aoss_client.create_security_policy(
                    name=encryption_policy_name,
                    type='encryption',
                    policy=json.dumps(encryption_policy),
                    description=f'Encryption policy for {collection_name}'
                )
                logger.info(f"    Encryption policy creata: {encryption_policy_name}")
            except self.aoss_client.exceptions.ConflictException:
                logger.info(f"     Encryption policy gi esistente: {encryption_policy_name}")
            
            # 2. Network Policy (max 32 chars: "kb-net-1761695573" = 18 chars)
            network_policy_name = f"kb-net-{timestamp}"
            network_policy = [
                {
                    "Rules": [
                        {
                            "ResourceType": "collection",
                            "Resource": [f"collection/{collection_name}"]
                        }
                    ],
                    "AllowFromPublic": True
                }
            ]
            
            try:
                self.aoss_client.create_security_policy(
                    name=network_policy_name,
                    type='network',
                    policy=json.dumps(network_policy),
                    description=f'Network policy for {collection_name}'
                )
                logger.info(f"    Network policy creata: {network_policy_name}")
            except self.aoss_client.exceptions.ConflictException:
                logger.info(f"     Network policy gi esistente: {network_policy_name}")
            
            # 3. Data Access Policy (max 32 chars: "kb-acc-1761695573" = 18 chars)
            # Ottieni l'account ID corrente e caller identity
            sts_client = boto3.client('sts', region_name=self.aws_region)
            caller_identity = sts_client.get_caller_identity()
            account_id = caller_identity['Account']
            caller_arn = caller_identity['Arn']
            
            # Estrai il ruolo corrente dall'ARN
            # ARN esempio: arn:aws:sts::123456789012:assumed-role/RoleName/session
            # o: arn:aws:iam::123456789012:user/UserName
            principals = []
            
            if ':assumed-role/' in caller_arn:
                # Estrai il nome del ruolo dall'assumed-role ARN
                role_name = caller_arn.split(':assumed-role/')[1].split('/')[0]
                principals.append(f"arn:aws:iam::{account_id}:role/{role_name}")
            elif ':user/' in caller_arn:
                # Usa l'user ARN direttamente
                principals.append(caller_arn)
            
            # SEMPRE aggiungi anche root per garantire accesso
            principals.append(f"arn:aws:iam::{account_id}:root")
            
            # Aggiungi il ruolo KB se fornito
            if kb_role_arn:
                principals.append(kb_role_arn)
                logger.info(f"    Aggiunto KB role ai principals: {kb_role_arn}")
            
            # Rimuovi duplicati
            principals = list(set(principals))
            logger.info(f"    Principals configurati: {len(principals)}")
            for principal in principals:
                logger.info(f"      - {principal}")
            
            data_access_policy_name = f"kb-acc-{timestamp}"
            data_access_policy = [
                {
                    "Rules": [
                        {
                            "ResourceType": "collection",
                            "Resource": [f"collection/{collection_name}"],
                            "Permission": [
                                "aoss:CreateCollectionItems",
                                "aoss:UpdateCollectionItems",
                                "aoss:DescribeCollectionItems"
                            ]
                        },
                        {
                            "ResourceType": "index",
                            "Resource": [f"index/{collection_name}/*"],
                            "Permission": [
                                "aoss:CreateIndex",
                                "aoss:DescribeIndex",
                                "aoss:ReadDocument",
                                "aoss:WriteDocument",
                                "aoss:UpdateIndex",
                                "aoss:DeleteIndex"
                            ]
                        }
                    ],
                    "Principal": principals
                }
            ]
            
            try:
                self.aoss_client.create_access_policy(
                    name=data_access_policy_name,
                    type='data',
                    policy=json.dumps(data_access_policy),
                    description=f'Data access policy for {collection_name}'
                )
                logger.info(f"    Data access policy creata: {data_access_policy_name}")
            except self.aoss_client.exceptions.ConflictException:
                logger.info(f"     Data access policy gi esistente: {data_access_policy_name}")
                # Aggiorna la policy esistente con i nuovi principals
                try:
                    self.aoss_client.update_access_policy(
                        name=data_access_policy_name,
                        type='data',
                        policy=json.dumps(data_access_policy),
                        policyVersion=self.get_policy_version(data_access_policy_name, 'data'),
                        description=f'Data access policy for {collection_name} (updated)'
                    )
                    logger.info(f"    Data access policy aggiornata con nuovi principals")
                except Exception as update_error:
                    logger.warning(f"     Impossibile aggiornare policy: {update_error}")
            
            logger.info(" Security policies configurate con successo")
            
            # Attendi che le policies si propaghino
            logger.info(" Attendo propagazione security policies (15 secondi)...")
            time.sleep(15)
            
            return True
            
        except Exception as e:
            logger.error(f" Errore creazione security policies: {e}")
            return False
    
    def find_existing_opensearch_collection(self) -> Optional[str]:
        """
        Cerca una collection OpenSearch Serverless esistente
        Returns:
            ARN della collection se trovata, None altrimenti
        """
        try:
            response = self.aoss_client.list_collections()
            for collection_summary in response.get('collectionSummaries', []):
                collection_name = collection_summary['name']
                if collection_name.startswith('kb-collection-'):
                    collection_id = collection_summary['id']
                    collection_arn = collection_summary['arn']
                    status = collection_summary['status']
                    
                    logger.info(f" Collection esistente trovata: {collection_name} (status: {status})")
                    
                    # Se  ACTIVE, ritorna subito
                    if status == 'ACTIVE':
                        return collection_arn
                    
                    # Se sta venendo creata, attendi
                    if status == 'CREATING':
                        logger.info(" Collection in fase di creazione, attendo...")
                        return self.wait_for_collection_active(collection_id, collection_arn)
                    
            return None
        except Exception as e:
            logger.warning(f"  Errore ricerca collection: {e}")
            return None
    
    def wait_for_collection_active(self, collection_id: str, collection_arn: str) -> Optional[str]:
        """
        Attende che una collection diventi ACTIVE
        Args:
            collection_id: ID della collection
            collection_arn: ARN della collection
        Returns:
            ARN se diventa ACTIVE, None altrimenti
        """
        max_wait = 120  # 2 minuti
        elapsed = 0
        
        while elapsed < max_wait:
            try:
                batch_response = self.aoss_client.batch_get_collection(ids=[collection_id])
                
                if batch_response['collectionDetails']:
                    status = batch_response['collectionDetails'][0]['status']
                    logger.info(f"   Status: {status}")
                    
                    if status == 'ACTIVE':
                        logger.info(" Collection attiva!")
                        return collection_arn
                    elif status == 'FAILED':
                        logger.error(" Collection fallita!")
                        return None
                
                time.sleep(10)
                elapsed += 10
            except Exception as e:
                logger.warning(f"  Errore verifica status: {e}")
                time.sleep(10)
                elapsed += 10
        
        logger.warning("  Timeout attesa collection attiva")
        return None
    
    def create_opensearch_collection(self, kb_role_arn: Optional[str] = None) -> Optional[str]:
        """
        Crea una collection OpenSearch Serverless per la Knowledge Base
        Args:
            kb_role_arn: ARN del ruolo IAM della Knowledge Base (opzionale)
        Returns:
            ARN della collection se successo, None altrimenti
        """
        # Controlla se esiste gi una collection
        existing_collection = self.find_existing_opensearch_collection()
        if existing_collection:
            logger.info(f"  Riuso collection esistente: {existing_collection}")
            return existing_collection
        
        collection_name = f"kb-collection-{int(time.time())}"
        
        logger.info(f" Creazione OpenSearch Serverless Collection: {collection_name}...")
        
        try:
            # Step 1: Crea security policies PRIMA della collection
            if not self.create_aoss_security_policies(collection_name, kb_role_arn):
                logger.error(" Impossibile creare security policies")
                return None
            
            # Step 2: Crea collection
            logger.info(f" Creazione collection: {collection_name}...")
            response = self.aoss_client.create_collection(
                name=collection_name,
                type='VECTORSEARCH',
                description='Collection per Knowledge Base Landing Zone'
            )
            
            collection_id = response['createCollectionDetail']['id']
            collection_arn = response['createCollectionDetail']['arn']
            
            logger.info(f" Collection creata: {collection_name}")
            logger.info(f"   ID: {collection_id}")
            logger.info(f"   ARN: {collection_arn}")
            
            # Step 3: Attendi che la collection sia attiva
            logger.info(" Attendo che la collection diventi attiva (pu richiedere 1-2 minuti)...")
            collection_arn = self.wait_for_collection_active(collection_id, collection_arn)
            
            if collection_arn:
                # Attendi 30 secondi dopo che diventa ACTIVE per stabilizzazione completa
                logger.info(" Collection attiva, attendo 30 secondi per stabilizzazione completa...")
                logger.info("   (necessario per creazione indici interni OpenSearch)")
                time.sleep(30)
            
            return collection_arn
            
        except Exception as e:
            logger.error(f" Errore creazione collection OpenSearch: {e}")
            return None
    
    def create_opensearch_index(self, collection_arn: str) -> Optional[str]:
        """
        Crea l'indice vector in OpenSearch Serverless
        Args:
            collection_arn: ARN della collection OpenSearch
        Returns:
            Nome dell'indice se successo, None altrimenti
        """
        index_name = f"bedrock-kb-index-{int(time.time())}"
        
        logger.info(f" Creazione indice vector OpenSearch: {index_name}...")
        
        try:
            from opensearchpy import OpenSearch, RequestsHttpConnection, AWSV4SignerAuth
            import boto3
            
            # Estrai l'endpoint della collection dall'ARN
            # ARN: arn:aws:aoss:region:account:collection/collection-id
            collection_id = collection_arn.split('/')[-1]
            
            # Ottieni l'endpoint della collection
            collection_details = self.aoss_client.batch_get_collection(ids=[collection_id])
            if not collection_details['collectionDetails']:
                logger.error(" Impossibile ottenere dettagli collection")
                return None
            
            collection_endpoint = collection_details['collectionDetails'][0]['collectionEndpoint']
            # Rimuovi https:// se presente
            host = collection_endpoint.replace('https://', '')
            
            logger.info(f"    Endpoint collection: {collection_endpoint}")
            
            # Crea client OpenSearch con autenticazione AWS
            credentials = boto3.Session().get_credentials()
            auth = AWSV4SignerAuth(credentials, self.aws_region, 'aoss')
            
            client = OpenSearch(
                hosts=[{'host': host, 'port': 443}],
                http_auth=auth,
                use_ssl=True,
                verify_certs=True,
                connection_class=RequestsHttpConnection,
                timeout=30
            )
            
            # Definisci il mapping dell'indice per vector search
            index_body = {
                "settings": {
                    "index.knn": True
                },
                "mappings": {
                    "properties": {
                        "bedrock-knowledge-base-default-vector": {
                            "type": "knn_vector",
                            "dimension": 1536,
                            "method": {
                                "engine": "faiss",
                                "space_type": "l2",
                                "name": "hnsw",
                                "parameters": {}
                            }
                        },
                        "AMAZON_BEDROCK_TEXT_CHUNK": {
                            "type": "text"
                        },
                        "AMAZON_BEDROCK_METADATA": {
                            "type": "text"
                        }
                    }
                }
            }
            
            # Crea l'indice
            response = client.indices.create(index=index_name, body=index_body)
            
            logger.info(f" Indice vector creato: {index_name}")
            logger.info(f"   Dimensione vettori: 1536 (Titan Embeddings)")
            logger.info(f"   Engine: FAISS (HNSW)")
            
            return index_name
            
        except ImportError:
            logger.error(" Libreria 'opensearch-py' non installata")
            logger.info(" Installa con: pip install opensearch-py")
            return None
        except Exception as e:
            logger.error(f" Errore creazione indice OpenSearch: {e}")
            return None
    
    def find_existing_knowledge_base(self) -> Optional[str]:
        """
        Cerca una Knowledge Base esistente
        Returns:
            ID della KB se trovata, None altrimenti
        """
        try:
            response = self.bedrock_agent.list_knowledge_bases(maxResults=100)
            
            for kb_summary in response.get('knowledgeBaseSummaries', []):
                kb_name = kb_summary['name']
                if kb_name == self.kb_name:
                    kb_id = kb_summary['knowledgeBaseId']
                    status = kb_summary['status']
                    logger.info(f" Knowledge Base esistente trovata: {kb_name} (ID: {kb_id}, status: {status})")
                    return kb_id
            
            return None
        except Exception as e:
            logger.warning(f"  Errore ricerca Knowledge Base: {e}")
            return None
    
    def find_existing_data_source(self, kb_id: str) -> Optional[str]:
        """
        Cerca un Data Source esistente per una Knowledge Base
        Args:
            kb_id: ID della Knowledge Base
        Returns:
            ID del Data Source se trovato, None altrimenti
        """
        try:
            response = self.bedrock_agent.list_data_sources(
                knowledgeBaseId=kb_id,
                maxResults=100
            )
            
            for ds_summary in response.get('dataSourceSummaries', []):
                ds_id = ds_summary['dataSourceId']
                ds_name = ds_summary['name']
                status = ds_summary['status']
                logger.info(f" Data Source esistente trovato: {ds_name} (ID: {ds_id}, status: {status})")
                return ds_id
            
            return None
        except Exception as e:
            logger.warning(f"  Errore ricerca Data Source: {e}")
            return None
    
    def create_knowledge_base(self, bucket_name: str, role_arn: str, collection_arn: str) -> Optional[str]:
        """
        Crea la Knowledge Base su Amazon Bedrock
        Args:
            bucket_name: Nome del bucket S3 con i documenti
            role_arn: ARN del ruolo IAM
            collection_arn: ARN della collection OpenSearch Serverless
        Returns:
            ID della Knowledge Base se successo, None altrimenti
        """
        # Controlla se esiste gi una Knowledge Base
        existing_kb = self.find_existing_knowledge_base()
        
        if existing_kb:
            logger.info(f"  Riuso Knowledge Base esistente: {existing_kb}")
            kb_id = existing_kb
            kb_created = False  # KB gi esistente
        else:
            logger.info(f" Creazione Knowledge Base: {self.kb_name}...")
            
            # Step 0: Crea l'indice vector in OpenSearch
            logger.info(" Creazione indice vector in OpenSearch Serverless...")
            index_name = self.create_opensearch_index(collection_arn)
            if not index_name:
                logger.error(" Impossibile creare indice OpenSearch")
                return None
            
            # Attendi che l'indice si stabilizzi
            logger.info(" Attendo stabilizzazione indice (10 secondi)...")
            time.sleep(10)
            
            # Retry logic per gestire race condition con indice OpenSearch
            max_attempts = 3
            retry_delay = 20  # secondi
            
            for attempt in range(1, max_attempts + 1):
                try:
                    logger.info(f" Tentativo {attempt}/{max_attempts}: Creazione Knowledge Base con OpenSearch Serverless...")
                    
                    kb_response = self.bedrock_agent.create_knowledge_base(
                        name=self.kb_name,
                        description="Knowledge Base per documentazione Landing Zone AWS",
                        roleArn=role_arn,
                        knowledgeBaseConfiguration={
                            'type': 'VECTOR',
                            'vectorKnowledgeBaseConfiguration': {
                                'embeddingModelArn': f'arn:aws:bedrock:{self.aws_region}::foundation-model/amazon.titan-embed-text-v1'
                            }
                        },
                        storageConfiguration={
                            'type': 'OPENSEARCH_SERVERLESS',
                            'opensearchServerlessConfiguration': {
                                'collectionArn': collection_arn,
                                'vectorIndexName': index_name,
                                'fieldMapping': {
                                    'vectorField': 'bedrock-knowledge-base-default-vector',
                                    'textField': 'AMAZON_BEDROCK_TEXT_CHUNK',
                                    'metadataField': 'AMAZON_BEDROCK_METADATA'
                                }
                            }
                        }
                    )
                    
                    kb_id = kb_response['knowledgeBase']['knowledgeBaseId']
                    kb_arn = kb_response['knowledgeBase']['knowledgeBaseArn']
                    
                    logger.info(f" Knowledge Base creata: {kb_id}")
                    logger.info(f"   ARN: {kb_arn}")
                    kb_created = True
                    break  # Successo, esci dal loop retry
                    
                except ClientError as e:
                    error_code = e.response['Error']['Code']
                    error_msg = e.response['Error']['Message']
                    
                    if attempt < max_attempts:
                        logger.warning(f"  Tentativo {attempt} fallito: {error_code} - {error_msg}")
                        logger.info(f" Riprovo tra {retry_delay} secondi...")
                        time.sleep(retry_delay)
                    else:
                        logger.error(f" Creazione Knowledge Base fallita dopo {max_attempts} tentativi")
                        logger.error(f"   Errore: {error_code} - {error_msg}")
                        return None
        
        # Attendi che la Knowledge Base diventi ACTIVE
        logger.info(f"[WAIT] Attendo che la Knowledge Base diventi ACTIVE (pu richiedere 30-60 secondi)...")
        max_wait_attempts = 30  # 30 tentativi x 5 secondi = 2.5 minuti max
        for wait_attempt in range(1, max_wait_attempts + 1):
            try:
                kb_status_response = self.bedrock_agent.get_knowledge_base(
                    knowledgeBaseId=kb_id
                )
                kb_status = kb_status_response['knowledgeBase']['status']
                
                if kb_status == 'ACTIVE':
                    logger.info(f"[OK] Knowledge Base ora ACTIVE, posso procedere con Data Source")
                    break
                elif kb_status == 'FAILED':
                    logger.error(f"[ERROR] Knowledge Base in stato FAILED, impossibile continuare")
                    return None
                else:
                    if wait_attempt % 6 == 0:  # Log ogni 30 secondi
                        logger.info(f"   Stato attuale: {kb_status}, attendo ancora...")
                    time.sleep(5)
                    
            except ClientError as e:
                logger.warning(f"[WARN] Errore controllo stato KB: {e}")
                time.sleep(5)
        else:
            logger.error(f"[ERROR] Timeout: Knowledge Base non diventata ACTIVE dopo {max_wait_attempts * 5} secondi")
            logger.error(f"   Puoi creare manualmente il Data Source dalla console AWS")
            return kb_id  # Ritorno comunque il KB_ID, l'utente pu completare manualmente
        
        # Step 2: Controlla/Crea Data Source S3
        existing_ds = self.find_existing_data_source(kb_id)
        
        if existing_ds:
            logger.info(f"  Data Source gi esistente: {existing_ds}")
            logger.info(f"  Se vuoi ricaricare i documenti, avvia un nuovo ingestion job dalla console AWS")
        else:
            logger.info(f" Creazione Data Source per bucket S3: {bucket_name}...")
            
            try:
                ds_response = self.bedrock_agent.create_data_source(
                    knowledgeBaseId=kb_id,
                    name=f"{self.kb_name}-DataSource",
                    description="Data Source per documentazione Landing Zone da S3",
                    dataSourceConfiguration={
                        'type': 'S3',
                        's3Configuration': {
                            'bucketArn': f'arn:aws:s3:::{bucket_name}'
                            # Rimosso inclusionPrefixes - se vuoto non  valido
                        }
                    },
                    vectorIngestionConfiguration={
                        'chunkingConfiguration': {
                            'chunkingStrategy': 'FIXED_SIZE',
                            'fixedSizeChunkingConfiguration': {
                                'maxTokens': 300,
                                'overlapPercentage': 20
                            }
                        }
                    }
                )
                
                ds_id = ds_response['dataSource']['dataSourceId']
                logger.info(f" Data Source creato: {ds_id}")
                
                # Step 3: Avvia ingestion dei documenti
                logger.info(f" Avvio ingestion documenti...")
                
                ingestion_response = self.bedrock_agent.start_ingestion_job(
                    knowledgeBaseId=kb_id,
                    dataSourceId=ds_id,
                    description="Ingestion iniziale documentazione Landing Zone"
                )
                
                ingestion_job_id = ingestion_response['ingestionJob']['ingestionJobId']
                logger.info(f" Ingestion job avviato: {ingestion_job_id}")
                logger.info(f" L'ingestion dei documenti richieder alcuni minuti...")
                
                # Monitoraggio ingestion (opzionale - non blocchiamo)
                logger.info(f"  Puoi monitorare lo stato dell'ingestion nella console AWS Bedrock")
                
            except ClientError as e:
                logger.error(f" Errore creazione Data Source: {e}")
                return None
        
        return kb_id
    
    def update_env_file(self, kb_id: str):
        """
        Aggiorna il file .env con l'ID della Knowledge Base
        Args:
            kb_id: ID della Knowledge Base creata
        """
        env_path = Path(__file__).parent.parent / '.env'
        
        logger.info(f" Aggiornamento file .env con KB_ID...")
        
        try:
            # Leggi il contenuto esistente
            with open(env_path, 'r') as f:
                lines = f.readlines()
            
            # Cerca e sostituisci o aggiungi KB_ID
            kb_line_found = False
            for i, line in enumerate(lines):
                if line.startswith('KNOWLEDGE_BASE_ID='):
                    lines[i] = f'KNOWLEDGE_BASE_ID={kb_id}\n'
                    kb_line_found = True
                    break
            
            if not kb_line_found:
                lines.append(f'\n# Knowledge Base ID\nKNOWLEDGE_BASE_ID={kb_id}\n')
            
            # Scrivi il file aggiornato
            with open(env_path, 'w') as f:
                f.writelines(lines)
            
            logger.info(f" File .env aggiornato: KNOWLEDGE_BASE_ID={kb_id}")
            
        except Exception as e:
            logger.error(f" Errore aggiornamento .env: {e}")
    
    def run(self):
        """Esegue l'intero processo di setup"""
        logger.info("=" * 80)
        logger.info("[DEPLOY] INIZIO SETUP KNOWLEDGE BASE PER AMAZON BEDROCK")
        logger.info("=" * 80)
        
        # Step 0: Controlla se esiste gi un KB_ID nel .env
        env_path = Path(__file__).parent.parent / '.env'
        load_dotenv(env_path)
        existing_kb_id = os.getenv('KNOWLEDGE_BASE_ID', '').strip()
        
        if existing_kb_id and existing_kb_id != "":
            logger.info(f"\n[INFO] Knowledge Base ID trovato nel .env: {existing_kb_id}")
            logger.info(f"[VERIFY] Verifico se esiste su AWS nella region {self.aws_region}...")
            
            # Inizializza client AWS per verifica
            if not self.init_aws_clients():
                logger.error("[ERROR] Impossibile inizializzare client AWS per verifica")
                return False
            
            # Verifica esistenza su AWS
            if self.verify_kb_exists(existing_kb_id):
                logger.info("\n[SUCCESS] Knowledge Base esistente verificata!")
                logger.info(f"[INFO] Uso KB esistente: {existing_kb_id}")
                logger.info("=" * 80)
                
                # Output parseable per deploy-all.sh
                print(f"\n<!-- PARSEABLE_OUTPUT -->")
                print(f"Knowledge Base ID: {existing_kb_id}")
                print(f"Status: EXISTING")
                print(f"<!-- END_PARSEABLE_OUTPUT -->")
                
                return True
            else:
                logger.warning("\n[WARN] Knowledge Base ID nel .env NON valido!")
                logger.warning(f"[WARN] KB {existing_kb_id} non trovata su AWS o inaccessibile")
                logger.warning(f"[ACTION] Procedo con creazione NUOVO Knowledge Base...")
                # Pulisci il KB_ID nel .env prima di creare nuovo
                self.update_env_file("")
        else:
            logger.info("\n[INFO] KNOWLEDGE_BASE_ID non presente o vuoto nel .env")
            logger.info("[ACTION] Procedo con creazione nuovo Knowledge Base...")
        
        # Controlla se esiste gi il clone del repository
        skip_clone = False
        if self.clone_dir.exists() and any(self.clone_dir.iterdir()):
            logger.info("\n[INFO] RILEVATO: Directory landingzone-clone gi esistente")
            logger.info(f"   Percorso: {self.clone_dir}")
            logger.info("   [OK] Salto Step 1 (Clone) e Step 2 (Disconnessione VPN)")
            logger.info("   Se vuoi riclonare il repository, elimina la cartella landingzone-clone")
            skip_clone = True
        
        if not skip_clone:
            # Step 1: Clone repo GitLab (con VPN)
            logger.info("\n[CLONE] STEP 1: Clone Repository GitLab")
            if not self.clone_gitlab_repo():
                logger.error("[ERROR] Setup fallito: impossibile clonare il repository")
                return False
            
            # Step 2: Disconnessione VPN
            logger.info("\n[RETRY] STEP 2: Disconnessione VPN")
            if not self.disconnect_vpn():
                logger.error("[ERROR] Setup fallito: VPN ancora connessa")
                return False
        else:
            logger.info("\n[SKIP] STEP 1-2: Saltati (repository gi clonato)")
        
        # Step 3: Inizializza client AWS (se non gi fatto per verifica KB)
        if not self.bedrock_agent:
            logger.info("\n[KB] STEP 3: Inizializzazione Client AWS")
            if not self.init_aws_clients():
                logger.error("[ERROR] Setup fallito: errore inizializzazione AWS")
                return False
        else:
            logger.info("\n[SKIP] STEP 3: Client AWS gi inizializzati (usati per verifica KB)")
        
        # Step 4: Crea bucket S3
        logger.info("\n[S3] STEP 4: Creazione Bucket S3")
        bucket_name = self.create_s3_bucket()
        if not bucket_name:
            logger.error("[ERROR] Setup fallito: errore creazione bucket S3")
            return False
        
        # Step 5: Upload documenti
        logger.info("\n[UPLOAD] STEP 5: Upload Documenti su S3")
        if not self.upload_documents_to_s3(bucket_name):
            logger.error("[ERROR] Setup fallito: errore upload documenti")
            return False
        
        # Step 6: Crea ruolo IAM
        logger.info("\n[IAM] STEP 6: Creazione Ruolo IAM")
        role_arn = self.create_kb_iam_role()
        if not role_arn:
            logger.error("[ERROR] Setup fallito: errore creazione ruolo IAM")
            return False
        
        # Step 7: Crea OpenSearch Serverless Collection (con il ruolo IAM per le policies)
        logger.info("\n[OPENSEARCH] STEP 7: Creazione OpenSearch Serverless Collection")
        collection_arn = self.create_opensearch_collection(kb_role_arn=role_arn)
        if not collection_arn:
            logger.error("[ERROR] Setup fallito: errore creazione OpenSearch collection")
            return False
        
        # Step 8: Crea Knowledge Base
        logger.info("\n[KB] STEP 8: Creazione Knowledge Base")
        kb_id = self.create_knowledge_base(bucket_name, role_arn, collection_arn)
        if not kb_id:
            logger.error("[ERROR] Setup fallito: errore creazione Knowledge Base")
            return False
        
        # Step 9: Aggiorna .env
        logger.info("\n[CONFIG] STEP 9: Aggiornamento file .env")
        self.update_env_file(kb_id)
        
        # Riepilogo finale
        logger.info("\n" + "=" * 80)
        logger.info("[SUCCESS] SETUP COMPLETATO CON SUCCESSO!")
        logger.info("=" * 80)
        logger.info(f"[INFO] Riepilogo:")
        logger.info(f"    Bucket S3: {bucket_name}")
        logger.info(f"    Ruolo IAM: {role_arn}")
        logger.info(f"    OpenSearch Collection: {collection_arn}")
        logger.info(f"    Knowledge Base ID: {kb_id}")
        logger.info(f"    File .env aggiornato con KNOWLEDGE_BASE_ID")
        logger.info("\n[INFO] Prossimi passi:")
        logger.info("   1. Attendi completamento ingestion (verifica in console AWS)")
        logger.info("   2. Riavvia l'applicazione per usare la nuova Knowledge Base")
        logger.info("   3. Testa l'integrazione con Amazon Bedrock")
        logger.info("=" * 80)
        
        # Output parseable per deploy-all.sh
        print(f"\n<!-- PARSEABLE_OUTPUT -->")
        print(f"Knowledge Base ID: {kb_id}")
        print(f"S3 Bucket: {bucket_name}")
        print(f"IAM Role ARN: {role_arn}")
        print(f"OpenSearch Collection ARN: {collection_arn}")
        print(f"<!-- END_PARSEABLE_OUTPUT -->")
        
        return True


def main():
    """Entry point dello script"""
    try:
        setup = KnowledgeBaseSetup()
        success = setup.run()
        sys.exit(0 if success else 1)
        
    except KeyboardInterrupt:
        logger.warning("\n  Setup interrotto dall'utente")
        sys.exit(1)
    except Exception as e:
        logger.error(f"\n Errore fatale: {e}", exc_info=True)
        sys.exit(1)


if __name__ == "__main__":
    main()

