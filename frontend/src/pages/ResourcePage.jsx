import { Navigate, useParams } from 'react-router-dom';
import CrudPage from '../components/crud/crudPage';
import { resources } from '../config/resources';
import { useAuth } from '../context/AuthContext';
import { useNotify } from '../context/NotifyContext';

export default function ResourcePage() {
  const { resource } = useParams();
  const { user } = useAuth();
  const notify = useNotify();
  if (!resources[resource]) {
    return <Navigate to={user?.role === 'patient' ? '/appointments' : '/patients'} replace />;
  }
  if (user?.role === 'patient' && resource !== 'appointments') {
    return <Navigate to="/appointments" replace />;
  }
  return <CrudPage key={resource} resource={resource} notify={notify} />;
}